import type { SupabaseClient } from "npm:@supabase/supabase-js@2.95.0";

import {
  RazorpayApiError,
  razorpayRequest,
} from "./razorpay.ts";

type CancellationRefundResult = {
  status:
    | "not_requested"
    | "awaiting_payment_capture"
    | "pending"
    | "processed"
    | "failed";
};

type RefundableAttempt = {
  id: string;
  provider_payment_id: string | null;
  amount_paise: number;
  currency: string;
  cancellation_refund_idempotency_key: string | null;
  cancellation_refund_amount_paise: number | null;
  cancellation_refund_id: string | null;
};

type RazorpayRefund = {
  id: string;
  payment_id: string;
  amount: number;
  currency: string;
  status: string;
};

function normalizedRefundStatus(
  value: unknown,
): "pending" | "processed" | "failed" {
  const status = value?.toString().trim().toLowerCase();
  if (status === "processed") return "processed";
  if (status === "failed") return "failed";
  return "pending";
}

async function recordRefund(
  admin: SupabaseClient,
  orderId: number,
  attempt: RefundableAttempt,
  refund: RazorpayRefund,
): Promise<CancellationRefundResult> {
  if (
    !refund.id ||
    refund.payment_id !== attempt.provider_payment_id ||
    refund.amount !== attempt.cancellation_refund_amount_paise ||
    refund.currency?.toUpperCase() !== attempt.currency.toUpperCase()
  ) {
    throw new Error("razorpay_refund_response_mismatch");
  }

  const refundStatus = normalizedRefundStatus(refund.status);
  const { error: recordError } = await admin.rpc("record_razorpay_refund", {
    p_provider_refund_id: refund.id,
    p_provider_payment_id: refund.payment_id,
    p_amount_paise: refund.amount,
    p_currency: refund.currency,
    p_status: refundStatus,
  });
  if (recordError) {
    // Retry is safe: Razorpay returns the same refund for the same
    // X-Refund-Idempotency key, and the refund ledger is keyed by refund ID.
    throw new Error(`cancellation_refund_record_failed:${recordError.code}`);
  }

  const { error: attemptUpdateError } = await admin
    .from("payment_attempts")
    .update({
      cancellation_refund_id: refund.id,
      updated_at: new Date().toISOString(),
    })
    .eq("id", attempt.id)
    .is("cancellation_refund_id", null);
  if (attemptUpdateError) {
    // The refund ledger is already saved. A webhook or a later status refresh
    // can reconcile the order without submitting a second provider request.
    console.error("Could not store cancellation refund reference", {
      orderId,
      code: attemptUpdateError.code,
    });
  }

  await admin
    .from("orders")
    .update({
      cancellation_refund_status: refundStatus,
      cancellation_refund_error: null,
      cancellation_refund_amount_paise: refund.amount,
      updated_at: new Date().toISOString(),
    })
    .eq("id", orderId)
    .eq("status", "cancelled");

  return { status: refundStatus };
}

/**
 * Submit or safely reconcile the refund for a cancelled booking.
 *
 * The database stores a stable idempotency key before this helper is called.
 * Repeating the same provider request after a timeout therefore cannot create
 * a second refund. Captures that settle after cancellation enter this same
 * path from both the signed webhook and checkout verification function.
 */
export async function refundCancelledBooking(
  admin: SupabaseClient,
  orderId: number,
): Promise<CancellationRefundResult> {
  const { data: order, error: orderError } = await admin
    .from("orders")
    .select("id,status,cancellation_refund_status")
    .eq("id", orderId)
    .maybeSingle();

  if (orderError) {
    throw new Error(`cancellation_order_lookup_failed:${orderError.code}`);
  }
  if (!order || !["cancelled", "canceled"].includes(order.status)) {
    return { status: "not_requested" };
  }

  const currentStatus = order.cancellation_refund_status as CancellationRefundResult["status"];
  if (
    currentStatus === "processed" ||
    currentStatus === "not_requested" ||
    currentStatus === "failed"
  ) {
    return { status: currentStatus };
  }

  const { data: attemptData, error: attemptError } = await admin
    .from("payment_attempts")
    .select(
      "id,provider_payment_id,amount_paise,currency," +
        "cancellation_refund_idempotency_key," +
        "cancellation_refund_amount_paise,cancellation_refund_id",
    )
    .eq("order_id", orderId)
    .not("cancellation_refund_idempotency_key", "is", null)
    .order("created_at", { ascending: false })
    .limit(1)
    .maybeSingle();

  if (attemptError) {
    throw new Error(
      `cancellation_refund_attempt_lookup_failed:${attemptError.code}`,
    );
  }

  const attempt = attemptData as RefundableAttempt | null;
  if (
    !attempt ||
    !attempt.provider_payment_id ||
    !attempt.cancellation_refund_idempotency_key ||
    !attempt.cancellation_refund_amount_paise ||
    attempt.cancellation_refund_amount_paise <= 0
  ) {
    // An authorization can still be settling. The payment finalizer will
    // create the stable refund key once Razorpay confirms capture.
    return { status: currentStatus };
  }

  // When Razorpay has already returned a refund ID, query its current state
  // instead of submitting the request again. This also recovers missed webhooks.
  if (attempt.cancellation_refund_id) {
    try {
      const existingRefund = await razorpayRequest<RazorpayRefund>(
        `/refunds/${encodeURIComponent(attempt.cancellation_refund_id)}`,
      );
      return await recordRefund(admin, orderId, attempt, existingRefund);
    } catch (error) {
      if (error instanceof RazorpayApiError && error.status >= 400 && error.status < 500) {
        // Temporary provider lookup failures should not turn a known refund
        // into a false failure; preserve the pending state for a later check.
        return { status: "pending" };
      }
      if (error instanceof RazorpayApiError || error instanceof Error) {
        return { status: "pending" };
      }
      return { status: "pending" };
    }
  }

  let refund: RazorpayRefund;
  try {
    refund = await razorpayRequest<RazorpayRefund>(
      `/payments/${encodeURIComponent(attempt.provider_payment_id)}/refund`,
      {
        method: "POST",
        headers: {
          "X-Refund-Idempotency": attempt.cancellation_refund_idempotency_key,
        },
        body: {
          amount: attempt.cancellation_refund_amount_paise,
          notes: {
            testified_order_id: String(orderId),
            source: "testified_booking_cancellation",
          },
        },
      },
    );
  } catch (error) {
    if (error instanceof RazorpayApiError) {
      // A 409 can mean the same idempotent refund is still in progress. A
      // throttling or provider/server error is also ambiguous, so keep it
      // pending and retry with exactly the same idempotency key.
      if (error.status === 409 || error.status === 429 || error.status >= 500) {
        return { status: "pending" };
      }

      await admin
        .from("orders")
        .update({
          cancellation_refund_status: "failed",
          cancellation_refund_error: `razorpay_${error.providerCode}`.slice(0, 180),
          updated_at: new Date().toISOString(),
        })
        .eq("id", orderId)
        .eq("status", "cancelled");
      return { status: "failed" };
    }

    // Network errors do not prove that Razorpay rejected the request. Do not
    // mark a possible refund as failed; a later retry reuses the same key.
    return { status: "pending" };
  }

  return await recordRefund(admin, orderId, attempt, refund);
}
