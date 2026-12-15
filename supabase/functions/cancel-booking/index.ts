import {
  authenticateUser,
  createAdminClient,
  corsHeaders,
  jsonResponse,
  positiveSafeInteger,
  readJsonObject,
} from "../_shared/razorpay.ts";
import { refundCancelledBooking } from "../_shared/cancelled-booking-refund.ts";

function cancellationErrorCode(message: string): string {
  if (message.includes("booking_already_assigned")) {
    return "booking_already_assigned";
  }
  if (message.includes("booking_not_found")) return "booking_not_found";
  if (message.includes("captured_payment_attempt_missing")) {
    return "refund_review_required";
  }
  if (message.includes("booking_not_cancellable")) {
    return "booking_not_cancellable";
  }
  return "cancellation_failed";
}

Deno.serve(async (request: Request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (request.method !== "POST") {
    return jsonResponse({ error: "method_not_allowed" }, 405);
  }

  try {
    const admin = createAdminClient();
    const user = await authenticateUser(request, admin);
    if (!user) return jsonResponse({ error: "authentication_required" }, 401);

    const payload = await readJsonObject(request);
    const orderId = positiveSafeInteger(payload?.order_id);
    if (!orderId) {
      return jsonResponse({ error: "valid_booking_order_required" }, 400);
    }

    const { data, error } = await admin.rpc(
      "cancel_booking_before_agent_assignment",
      {
        p_order_id: orderId,
        p_user_id: user.id,
      },
    );

    if (error) {
      const message = error.message ?? "cancellation_failed";
      const code = cancellationErrorCode(message);
      const status = code === "booking_not_found"
        ? 404
        : code === "cancellation_failed"
        ? 500
        : 409;
      return jsonResponse({ error: code }, status);
    }

    const cancellation = data && typeof data === "object"
      ? data as Record<string, unknown>
      : {};
    const initialOrder = cancellation.order && typeof cancellation.order === "object"
      ? cancellation.order as Record<string, unknown>
      : null;
    if (!initialOrder) {
      return jsonResponse({ error: "invalid_cancellation_response" }, 500);
    }

    // Cancellation is final even if Razorpay is temporarily unavailable. The
    // stable idempotency key and pending state allow the refund to be retried
    // by webhook delivery or a later app request without double-refunding.
    try {
      await refundCancelledBooking(admin, orderId);
    } catch (error) {
      const code = error instanceof Error
        ? error.message.slice(0, 180)
        : "refund_processing_error";
      console.error("Booking cancelled; refund reconciliation is pending", {
        orderId,
        code,
      });
      await admin
        .from("orders")
        .update({
          cancellation_refund_status: "pending",
          cancellation_refund_error: "refund_reconciliation_pending",
          updated_at: new Date().toISOString(),
        })
        .eq("id", orderId)
        .eq("status", "cancelled");
    }

    const { data: latestOrder, error: latestOrderError } = await admin
      .from("orders")
      .select("*")
      .eq("id", orderId)
      .eq("user_id", user.id)
      .single();
    if (latestOrderError || !latestOrder) {
      return jsonResponse({ error: "cancellation_saved_refresh_required" }, 200);
    }

    return jsonResponse({
      order: latestOrder,
      refund_status: latestOrder.cancellation_refund_status ?? "not_requested",
    });
  } catch (error) {
    const code = error instanceof Error ? error.message : "cancellation_failed";
    console.error("cancel-booking failed", { code });
    return jsonResponse({ error: "cancellation_service_unavailable" }, 503);
  }
});
