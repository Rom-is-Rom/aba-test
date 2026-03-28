import {
  formatAmount,
  getPaywayConfig,
  hmacBase64,
  json,
  newItems,
  newTranId,
  parsePaywayJsonResponse,
  reqTimeUtc
} from "./_shared/payway.mjs";

export default async (req) => {
  if (req.method !== "POST") {
    return json({ error: "Method not allowed." }, 405);
  }

  try {
    const payload = await req.json();
    const { merchantId, apiKey, baseUrl } = getPaywayConfig();

    const amount = payload?.amount ?? 0.01;
    const currency = payload?.currency || "USD";
    const firstName = payload?.firstName || "Sandbox";
    const lastName = payload?.lastName || "Tester";
    const email = payload?.email || "sandbox@example.com";
    const phone = payload?.phone || "012345678";
    const itemName = payload?.itemName || "ABA Demo Payment";

    const reqTime = reqTimeUtc();
    const tranId = newTranId();
    const amountText = formatAmount(amount, currency);
    const items = newItems(itemName, amountText);
    const shipping = "0";
    const type = "purchase";
    const paymentOption = "abapay_khqr_deeplink";
    const returnUrl = "";
    const cancelUrl = "";
    const continueSuccessUrl = "";
    const returnDeeplink = "";
    const customFields = "";
    const returnParams = `netlify-demo:${tranId}`;
    const payout = "";
    const lifetime = "180";
    const additionalParams = "";
    const googlePayToken = "";
    const skipSuccessPage = "0";

    const hashString =
      reqTime +
      merchantId +
      tranId +
      amountText +
      items +
      shipping +
      firstName +
      lastName +
      email +
      phone +
      type +
      paymentOption +
      returnUrl +
      cancelUrl +
      continueSuccessUrl +
      returnDeeplink +
      currency +
      customFields +
      returnParams +
      payout +
      lifetime +
      additionalParams +
      googlePayToken +
      skipSuccessPage;

    const hash = hmacBase64(hashString, apiKey);

    const form = new FormData();
    const fields = {
      req_time: reqTime,
      merchant_id: merchantId,
      tran_id: tranId,
      firstname: firstName,
      lastname: lastName,
      email,
      phone,
      type,
      payment_option: paymentOption,
      items,
      shipping,
      amount: amountText,
      currency,
      return_url: returnUrl,
      cancel_url: cancelUrl,
      skip_success_page: skipSuccessPage,
      continue_success_url: continueSuccessUrl,
      return_deeplink: returnDeeplink,
      custom_fields: customFields,
      return_params: returnParams,
      view_type: "hosted_view",
      payment_gate: "0",
      payout,
      additional_params: additionalParams,
      lifetime,
      google_pay_token: googlePayToken,
      hash
    };

    for (const [key, value] of Object.entries(fields)) {
      form.append(key, String(value));
    }

    const response = await fetch(`${baseUrl}/api/payment-gateway/v1/payments/purchase`, {
      method: "POST",
      body: form
    });

    const parsed = await parsePaywayJsonResponse(response);
    const statusCode = response.ok ? 200 : response.status;

    return json(
      {
        ...parsed,
        request_meta: {
          tran_id: tranId,
          amount: amountText,
          currency
        }
      },
      statusCode
    );
  } catch (error) {
    return json({ error: error.message || "Unable to create payment." }, 500);
  }
};
