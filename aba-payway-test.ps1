[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Checkout', 'Qr', 'Check')]
    [string]$Mode,

    [Parameter(Mandatory = $true)]
    [string]$MerchantId,

    [Parameter(Mandatory = $true)]
    [string]$ApiKey,

    [Parameter(Mandatory = $false)]
    [decimal]$Amount = 0.01,

    [Parameter(Mandatory = $false)]
    [ValidateSet('USD', 'KHR')]
    [string]$Currency = 'USD',

    [Parameter(Mandatory = $false)]
    [string]$PaymentOption = '',

    [Parameter(Mandatory = $false)]
    [ValidateSet('purchase', 'pre-auth')]
    [string]$PurchaseType = 'purchase',

    [Parameter(Mandatory = $false)]
    [string]$FirstName = 'Sandbox',

    [Parameter(Mandatory = $false)]
    [string]$LastName = 'Tester',

    [Parameter(Mandatory = $false)]
    [string]$Email = 'sandbox@example.com',

    [Parameter(Mandatory = $false)]
    [string]$Phone = '012345678',

    [Parameter(Mandatory = $false)]
    [decimal]$Shipping = 0,

    [Parameter(Mandatory = $false)]
    [string]$TranId,

    [Parameter(Mandatory = $false)]
    [string]$ReturnUrl = '',

    [Parameter(Mandatory = $false)]
    [string]$CancelUrl = '',

    [Parameter(Mandatory = $false)]
    [ValidateSet(0, 1)]
    [int]$SkipSuccessPage = 0,

    [Parameter(Mandatory = $false)]
    [string]$ContinueSuccessUrl = '',

    [Parameter(Mandatory = $false)]
    [string]$CallbackUrl = '',

    [Parameter(Mandatory = $false)]
    [string]$ReturnDeeplinkJson = '',

    [Parameter(Mandatory = $false)]
    [string]$CustomFieldsJson = '',

    [Parameter(Mandatory = $false)]
    [string]$ReturnParams = '',

    [Parameter(Mandatory = $false)]
    [string]$PayoutJson = '',

    [Parameter(Mandatory = $false)]
    [string]$AdditionalParamsJson = '',

    [Parameter(Mandatory = $false)]
    [Nullable[int]]$Lifetime = $null,

    [Parameter(Mandatory = $false)]
    [ValidateSet('hosted_view', 'popup')]
    [string]$ViewType = 'hosted_view',

    [Parameter(Mandatory = $false)]
    [ValidateSet('template1', 'template2', 'template3', 'template3_color')]
    [string]$QrImageTemplate = 'template3_color',

    [Parameter(Mandatory = $false)]
    [string]$QrOutputPath = '',

    [Parameter(Mandatory = $false)]
    [switch]$Production
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function Convert-ToBase64 {
    param([string]$Text)

    return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text))
}

function Convert-OptionalBase64 {
    param([string]$Text)

    if ([string]::IsNullOrWhiteSpace($Text)) {
        return ''
    }

    return Convert-ToBase64 -Text $Text
}

function New-HmacBase64 {
    param(
        [string]$Message,
        [string]$Key
    )

    $hmac = [System.Security.Cryptography.HMACSHA512]::new([Text.Encoding]::UTF8.GetBytes($Key))
    try {
        $hashBytes = $hmac.ComputeHash([Text.Encoding]::UTF8.GetBytes($Message))
        return [Convert]::ToBase64String($hashBytes)
    }
    finally {
        $hmac.Dispose()
    }
}

function Format-Amount {
    param(
        [decimal]$Value,
        [string]$CurrencyCode
    )

    if ($CurrencyCode -eq 'KHR') {
        return ([int][Math]::Round($Value, 0, [MidpointRounding]::AwayFromZero)).ToString([System.Globalization.CultureInfo]::InvariantCulture)
    }

    return $Value.ToString('0.00', [System.Globalization.CultureInfo]::InvariantCulture)
}

function Format-Number {
    param([decimal]$Value)

    return $Value.ToString('0.##', [System.Globalization.CultureInfo]::InvariantCulture)
}

function New-TranId {
    $timestamp = (Get-Date).ToUniversalTime().ToString('yyMMddHHmmss')
    $random = Get-Random -Minimum 1000 -Maximum 9999
    return "t$timestamp$random"
}

function New-PaywayItems {
    param([string]$AmountText)

    $payload = '[{"name":"ABA Sandbox Test","quantity":1,"price":' + $AmountText + '}]'

    return Convert-ToBase64 -Text $payload
}

function Write-AutoSubmitHtml {
    param(
        [string]$ActionUrl,
        [hashtable]$Fields,
        [string]$TranIdValue
    )

    $hiddenInputs = foreach ($entry in $Fields.GetEnumerator()) {
        $name = [System.Net.WebUtility]::HtmlEncode([string]$entry.Key)
        $value = [System.Net.WebUtility]::HtmlEncode([string]$entry.Value)
        "    <input type=`"hidden`" name=`"$name`" value=`"$value`" />"
    }

    $html = @"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <meta name="viewport" content="width=device-width, initial-scale=1" />
  <title>ABA PayWay Sandbox Test</title>
  <style>
    body { font-family: Segoe UI, sans-serif; max-width: 720px; margin: 48px auto; padding: 0 16px; }
    code { background: #f4f4f4; padding: 2px 6px; }
  </style>
</head>
<body>
  <h1>Redirecting to ABA PayWay sandbox...</h1>
  <p>Transaction ID: <code>$TranIdValue</code></p>
  <p>If the checkout page does not open automatically, click the button below.</p>
  <form id="payway-form" method="post" action="$ActionUrl">
$($hiddenInputs -join [Environment]::NewLine)
    <button type="submit">Open ABA Checkout</button>
  </form>
  <script>
    document.getElementById('payway-form').submit();
  </script>
</body>
</html>
"@

    $tempFile = Join-Path ([IO.Path]::GetTempPath()) "aba-payway-$TranIdValue.html"
    [IO.File]::WriteAllText($tempFile, $html, [Text.Encoding]::UTF8)
    return $tempFile
}

function Save-Base64Png {
    param(
        [string]$Base64Text,
        [string]$OutputPath
    )

    if ([string]::IsNullOrWhiteSpace($Base64Text)) {
        return $null
    }

    $raw = $Base64Text
    if ($raw.StartsWith('data:', [System.StringComparison]::OrdinalIgnoreCase)) {
        $raw = $raw.Substring($raw.IndexOf(',') + 1)
    }

    $bytes = [Convert]::FromBase64String($raw)
    [IO.File]::WriteAllBytes($OutputPath, $bytes)
    return $OutputPath
}

function Invoke-PaywayJsonRequest {
    param(
        [string]$Uri,
        [string]$Body
    )

    try {
        return Invoke-RestMethod -Method Post -Uri $Uri -ContentType 'application/json' -Body $Body
    }
    catch [System.Net.WebException] {
        $response = $_.Exception.Response
        if ($null -eq $response) {
            throw
        }

        $stream = $response.GetResponseStream()
        $reader = [IO.StreamReader]::new($stream)
        try {
            $errorBody = $reader.ReadToEnd()
        }
        finally {
            $reader.Dispose()
            $stream.Dispose()
            $response.Dispose()
        }

        if ([string]::IsNullOrWhiteSpace($errorBody)) {
            throw
        }

        Write-Output $errorBody
        exit 1
    }
}

$reqTime = (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss')
$tranIdValue = if ([string]::IsNullOrWhiteSpace($TranId)) { New-TranId } else { $TranId }
$amountText = Format-Amount -Value $Amount -CurrencyCode $Currency
$items = New-PaywayItems -AmountText $amountText
$returnUrlEncoded = Convert-OptionalBase64 -Text $ReturnUrl
$callbackUrlEncoded = Convert-OptionalBase64 -Text $CallbackUrl
$returnDeeplinkEncoded = Convert-OptionalBase64 -Text $ReturnDeeplinkJson
$customFieldsEncoded = Convert-OptionalBase64 -Text $CustomFieldsJson
$payoutEncoded = Convert-OptionalBase64 -Text $PayoutJson
$additionalParamsEncoded = Convert-OptionalBase64 -Text $AdditionalParamsJson
$shippingText = Format-Number -Value $Shipping
$skipSuccessPageText = [string]$SkipSuccessPage
$lifetimeText = if ($null -ne $Lifetime) { [string]$Lifetime } else { '' }
$baseUrl = if ($Production) { 'https://checkout.payway.com.kh' } else { 'https://checkout-sandbox.payway.com.kh' }

switch ($Mode) {
    'Check' {
        if ([string]::IsNullOrWhiteSpace($TranId)) {
            throw 'TranId is required when Mode is Check.'
        }

        $tranIdValue = $TranId
        $checkHash = New-HmacBase64 -Message ($reqTime + $MerchantId + $tranIdValue) -Key $ApiKey
        $checkBody = @{
            req_time    = $reqTime
            merchant_id = $MerchantId
            tran_id     = $tranIdValue
            hash        = $checkHash
        } | ConvertTo-Json -Compress

        $checkResponse = Invoke-PaywayJsonRequest -Uri "$baseUrl/api/payment-gateway/v1/payments/check-transaction-2" -Body $checkBody
        $checkResponse | ConvertTo-Json -Depth 10
        return
    }
    'Checkout' {
        $hashString = $reqTime + $MerchantId + $tranIdValue + $amountText + $items + $shippingText + $FirstName + $LastName + $Email + $Phone + $PurchaseType + $PaymentOption + $returnUrlEncoded + $CancelUrl + $ContinueSuccessUrl + $returnDeeplinkEncoded + $Currency + $customFieldsEncoded + $ReturnParams + $payoutEncoded + $lifetimeText + $additionalParamsEncoded + '' + $skipSuccessPageText
        $hash = New-HmacBase64 -Message $hashString -Key $ApiKey

        $fields = [ordered]@{
            req_time             = $reqTime
            merchant_id          = $MerchantId
            tran_id              = $tranIdValue
            firstname            = $FirstName
            lastname             = $LastName
            email                = $Email
            phone                = $Phone
            type                 = $PurchaseType
            payment_option       = $PaymentOption
            items                = $items
            shipping             = $shippingText
            amount               = $amountText
            currency             = $Currency
            return_url           = $returnUrlEncoded
            cancel_url           = $CancelUrl
            skip_success_page    = $SkipSuccessPage
            continue_success_url = $ContinueSuccessUrl
            return_deeplink      = $returnDeeplinkEncoded
            custom_fields        = $customFieldsEncoded
            return_params        = $ReturnParams
            view_type            = $ViewType
            payment_gate         = 0
            payout               = $payoutEncoded
            additional_params    = $additionalParamsEncoded
            lifetime             = $lifetimeText
            google_pay_token     = ''
            hash                 = $hash
        }

        $launchFile = Write-AutoSubmitHtml -ActionUrl "$baseUrl/api/payment-gateway/v1/payments/purchase" -Fields $fields -TranIdValue $tranIdValue

        Write-Host "Opened ABA PayWay $Mode test for tran_id: $tranIdValue"
        Write-Host "Use this command to check the result later:"
        Write-Host ".\aba-payway-test.ps1 -Mode Check -MerchantId '$MerchantId' -ApiKey 'YOUR_API_KEY' -TranId '$tranIdValue'"

        Start-Process $launchFile
        return
    }
    'Qr' {
        $effectivePaymentOption = if ([string]::IsNullOrWhiteSpace($PaymentOption)) { 'abapay_khqr' } else { $PaymentOption }
        $effectiveLifetime = if ($null -ne $Lifetime) { [int]$Lifetime } else { 180 }
        $effectiveLifetimeText = [string]$effectiveLifetime
        $qrHashString = $reqTime + $MerchantId + $tranIdValue + $amountText + $items + $FirstName + $LastName + $Email + $Phone + $PurchaseType + $effectivePaymentOption + $callbackUrlEncoded + $returnDeeplinkEncoded + $Currency + $customFieldsEncoded + $ReturnParams + $payoutEncoded + $effectiveLifetimeText + $QrImageTemplate
        $qrHash = New-HmacBase64 -Message $qrHashString -Key $ApiKey

        $qrBody = [ordered]@{
            req_time          = $reqTime
            merchant_id       = $MerchantId
            tran_id           = $tranIdValue
            first_name        = $FirstName
            last_name         = $LastName
            email             = $Email
            phone             = $Phone
            amount            = [decimal]$amountText
            currency          = $Currency
            purchase_type     = $PurchaseType
            payment_option    = $effectivePaymentOption
            items             = $items
            callback_url      = $callbackUrlEncoded
            return_deeplink   = $returnDeeplinkEncoded
            custom_fields     = $customFieldsEncoded
            return_params     = $ReturnParams
            payout            = $payoutEncoded
            lifetime          = $effectiveLifetime
            qr_image_template = $QrImageTemplate
            hash              = $qrHash
        }

        $qrResponse = Invoke-PaywayJsonRequest -Uri "$baseUrl/api/payment-gateway/v1/payments/generate-qr" -Body ($qrBody | ConvertTo-Json -Compress)

        if ($qrResponse.qrImage) {
            $resolvedQrPath = if ([string]::IsNullOrWhiteSpace($QrOutputPath)) {
                Join-Path $PWD "aba-qr-$tranIdValue.png"
            }
            else {
                $QrOutputPath
            }

            $savedQr = Save-Base64Png -Base64Text $qrResponse.qrImage -OutputPath $resolvedQrPath
            if ($savedQr) {
                $qrResponse | Add-Member -NotePropertyName qr_image_path -NotePropertyValue $savedQr
            }
        }

        $qrResponse | ConvertTo-Json -Depth 10

        $qrImagePathProperty = $qrResponse.PSObject.Properties['qr_image_path']
        if ($qrImagePathProperty -and $qrImagePathProperty.Value) {
            Start-Process $qrImagePathProperty.Value
        }
        return
    }
}
