# ABA PayWay sandbox tools

This folder now has two local test options:

- [aba-payway-test.ps1](C:\Users\TUF\OneDrive\Documents\New%20project\aba-payway-test.ps1) for direct script testing
- [aba-payway-demo.ps1](C:\Users\TUF\OneDrive\Documents\New%20project\aba-payway-demo.ps1) for a local browser demo with a `Confirm Payment with ABA` button

It is also ready for Netlify deployment with:

- [netlify.toml](C:\Users\TUF\OneDrive\Documents\New%20project\netlify.toml)
- [create-payment.mjs](C:\Users\TUF\OneDrive\Documents\New%20project\netlify\functions\create-payment.mjs)
- [status.mjs](C:\Users\TUF\OneDrive\Documents\New%20project\netlify\functions\status.mjs)
- [.env.netlify.example](C:\Users\TUF\OneDrive\Documents\New%20project\.env.netlify.example)

## Netlify deployment

This is the best setup if you want to open the page on your phone and continue into ABA Mobile.

1. Push this project to GitHub.
2. In Netlify, create a new site from that repo.
3. Use these build settings:

- Publish directory: `public`
- Functions directory: `netlify/functions`
- Build command: leave blank

4. In Netlify `Project configuration > Environment variables`, add:

- `PAYWAY_MERCHANT_ID`
- `PAYWAY_API_KEY`
- `PAYWAY_BASE_URL`

For sandbox, use:

- `PAYWAY_BASE_URL=https://checkout-sandbox.payway.com.kh`

5. Redeploy the site after adding the environment variables.
6. Open the Netlify URL on your phone and tap `Confirm Payment with ABA`.

## Button flow demo

This is the closest test to the real website flow:

1. Start the local demo server:

```powershell
.\aba-payway-demo.ps1 `
  -MerchantId "YOUR_MERCHANT_ID" `
  -ApiKey "YOUR_SANDBOX_API_KEY" `
  -OpenBrowser
```

2. Open:

- `http://localhost:8080/`

3. Click `Confirm Payment with ABA`

What happens next:

- The backend creates a PayWay `purchase` transaction with `payment_option=abapay_khqr_deeplink`
- The frontend tries to open `abapay_deeplink`
- The page keeps polling `check-transaction-2`
- A fallback checkout link is shown if the ABA app does not open

## Direct script testing

### Generate a QR

```powershell
.\aba-payway-test.ps1 `
  -Mode Qr `
  -MerchantId "YOUR_MERCHANT_ID" `
  -ApiKey "YOUR_SANDBOX_API_KEY" `
  -Amount 0.01 `
  -Currency USD
```

### Check transaction status

```powershell
.\aba-payway-test.ps1 `
  -Mode Check `
  -MerchantId "YOUR_MERCHANT_ID" `
  -ApiKey "YOUR_SANDBOX_API_KEY" `
  -TranId "TRANSACTION_ID"
```

## Important

- Use sandbox credentials first.
- Keep the API key and RSA private key on the backend only.
- The frontend button flow in this demo is safe for local testing because the signing happens in PowerShell, not in browser JavaScript.
- Rotate any private key that was pasted into chat after testing.
