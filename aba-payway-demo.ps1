[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$MerchantId,

    [Parameter(Mandatory = $true)]
    [string]$ApiKey,

    [Parameter(Mandatory = $false)]
    [int]$Port = 8080,

    [Parameter(Mandatory = $false)]
    [switch]$Production,

    [Parameter(Mandatory = $false)]
    [switch]$OpenBrowser
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Add-Type -AssemblyName System.Net.Http

$script:BaseUrl = if ($Production) { 'https://checkout.payway.com.kh' } else { 'https://checkout-sandbox.payway.com.kh' }
$script:PublicDir = Join-Path $PSScriptRoot 'public'

function Convert-ToBase64 {
    param([string]$Text)

    return [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($Text))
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

function New-TranId {
    $timestamp = (Get-Date).ToUniversalTime().ToString('yyMMddHHmmss')
    $random = Get-Random -Minimum 1000 -Maximum 9999
    return "t$timestamp$random"
}

function New-PaywayItems {
    param(
        [string]$Label,
        [string]$AmountText
    )

    $safeLabel = if ([string]::IsNullOrWhiteSpace($Label)) { 'ABA Payment' } else { $Label }
    $payload = '[{"name":"' + $safeLabel.Replace('"', '\"') + '","quantity":1,"price":' + $AmountText + '}]'
    return Convert-ToBase64 -Text $payload
}

function Read-RequestBody {
    param([System.Net.HttpListenerRequest]$Request)

    $reader = [IO.StreamReader]::new($Request.InputStream, $Request.ContentEncoding)
    try {
        return $reader.ReadToEnd()
    }
    finally {
        $reader.Dispose()
    }
}

function Get-JsonValue {
    param(
        [object]$Object,
        [string]$PropertyName,
        [object]$DefaultValue
    )

    if ($null -eq $Object) {
        return $DefaultValue
    }

    $property = $Object.PSObject.Properties[$PropertyName]
    if ($null -eq $property) {
        return $DefaultValue
    }

    if ($null -eq $property.Value) {
        return $DefaultValue
    }

    if ($property.Value -is [string] -and [string]::IsNullOrWhiteSpace([string]$property.Value)) {
        return $DefaultValue
    }

    return $property.Value
}

function Write-JsonResponse {
    param(
        [System.Net.HttpListenerResponse]$Response,
        [object]$Data,
        [int]$StatusCode = 200
    )

    $json = $Data | ConvertTo-Json -Depth 12
    $bytes = [Text.Encoding]::UTF8.GetBytes($json)
    $Response.StatusCode = $StatusCode
    $Response.ContentType = 'application/json; charset=utf-8'
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.OutputStream.Close()
}

function Write-FileResponse {
    param(
        [System.Net.HttpListenerResponse]$Response,
        [string]$FilePath
    )

    if (-not (Test-Path -LiteralPath $FilePath)) {
        Write-JsonResponse -Response $Response -Data @{ error = 'Not found.' } -StatusCode 404
        return
    }

    $extension = [IO.Path]::GetExtension($FilePath).ToLowerInvariant()
    $contentType = switch ($extension) {
        '.html' { 'text/html; charset=utf-8' }
        '.js' { 'application/javascript; charset=utf-8' }
        '.css' { 'text/css; charset=utf-8' }
        default { 'application/octet-stream' }
    }

    $bytes = [IO.File]::ReadAllBytes($FilePath)
    $Response.StatusCode = 200
    $Response.ContentType = $contentType
    $Response.ContentLength64 = $bytes.Length
    $Response.OutputStream.Write($bytes, 0, $bytes.Length)
    $Response.OutputStream.Close()
}

function Invoke-PaywayMultipartPurchase {
    param(
        [string]$MerchantIdValue,
        [string]$ApiKeyValue,
        [hashtable]$Payload
    )

    $reqTime = (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss')
    $tranId = New-TranId
    $amountText = Format-Amount -Value ([decimal]$Payload.amount) -CurrencyCode $Payload.currency
    $items = New-PaywayItems -Label $Payload.item_name -AmountText $amountText
    $shipping = '0'
    $firstname = [string]$Payload.first_name
    $lastname = [string]$Payload.last_name
    $email = [string]$Payload.email
    $phone = [string]$Payload.phone
    $type = 'purchase'
    $paymentOption = 'abapay_khqr_deeplink'
    $returnUrl = ''
    $cancelUrl = ''
    $continueSuccessUrl = ''
    $returnDeeplink = ''
    $currency = [string]$Payload.currency
    $customFields = ''
    $returnParams = "local-demo:$tranId"
    $payout = ''
    $lifetime = '180'
    $additionalParams = ''
    $googlePayToken = ''
    $skipSuccessPage = '0'

    $hashString = $reqTime + $MerchantIdValue + $tranId + $amountText + $items + $shipping + $firstname + $lastname + $email + $phone + $type + $paymentOption + $returnUrl + $cancelUrl + $continueSuccessUrl + $returnDeeplink + $currency + $customFields + $returnParams + $payout + $lifetime + $additionalParams + $googlePayToken + $skipSuccessPage
    $hash = New-HmacBase64 -Message $hashString -Key $ApiKeyValue

    $fields = [ordered]@{
        req_time             = $reqTime
        merchant_id          = $MerchantIdValue
        tran_id              = $tranId
        firstname            = $firstname
        lastname             = $lastname
        email                = $email
        phone                = $phone
        type                 = $type
        payment_option       = $paymentOption
        items                = $items
        shipping             = $shipping
        amount               = $amountText
        currency             = $currency
        return_url           = $returnUrl
        cancel_url           = $cancelUrl
        skip_success_page    = $skipSuccessPage
        continue_success_url = $continueSuccessUrl
        return_deeplink      = $returnDeeplink
        custom_fields        = $customFields
        return_params        = $returnParams
        view_type            = 'hosted_view'
        payment_gate         = '0'
        payout               = $payout
        additional_params    = $additionalParams
        lifetime             = $lifetime
        google_pay_token     = $googlePayToken
        hash                 = $hash
    }

    $client = [System.Net.Http.HttpClient]::new()
    try {
        $content = [System.Net.Http.MultipartFormDataContent]::new()
        foreach ($pair in $fields.GetEnumerator()) {
            $stringContent = [System.Net.Http.StringContent]::new([string]$pair.Value, [Text.Encoding]::UTF8)
            $content.Add($stringContent, $pair.Key)
        }

        $response = $client.PostAsync("$script:BaseUrl/api/payment-gateway/v1/payments/purchase", $content).GetAwaiter().GetResult()
        $body = $response.Content.ReadAsStringAsync().GetAwaiter().GetResult()

        if (-not $response.IsSuccessStatusCode) {
            throw "PayWay purchase call failed with HTTP $([int]$response.StatusCode): $body"
        }

        $parsed = $body | ConvertFrom-Json
        $parsed | Add-Member -NotePropertyName request_meta -NotePropertyValue @{
            tran_id = $tranId
            amount = $amountText
            currency = $currency
        } -Force
        return $parsed
    }
    finally {
        $client.Dispose()
    }
}

function Invoke-PaywayCheck {
    param(
        [string]$MerchantIdValue,
        [string]$ApiKeyValue,
        [string]$TranIdValue
    )

    $reqTime = (Get-Date).ToUniversalTime().ToString('yyyyMMddHHmmss')
    $hash = New-HmacBase64 -Message ($reqTime + $MerchantIdValue + $TranIdValue) -Key $ApiKeyValue
    $body = @{
        req_time    = $reqTime
        merchant_id = $MerchantIdValue
        tran_id     = $TranIdValue
        hash        = $hash
    } | ConvertTo-Json -Compress

    try {
        return Invoke-RestMethod -Method Post -Uri "$script:BaseUrl/api/payment-gateway/v1/payments/check-transaction-2" -ContentType 'application/json' -Body $body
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

        return $errorBody | ConvertFrom-Json
    }
}

if (-not (Test-Path -LiteralPath $script:PublicDir)) {
    throw "Public directory not found: $script:PublicDir"
}

$listener = [System.Net.HttpListener]::new()
$prefix = "http://localhost:$Port/"
$listener.Prefixes.Add($prefix)
$listener.Start()

Write-Host "ABA demo server is running at $prefix"
Write-Host "Press Ctrl+C to stop."

if ($OpenBrowser) {
    Start-Process $prefix
}

try {
    while ($listener.IsListening) {
        $context = $listener.GetContext()
        $request = $context.Request
        $response = $context.Response

        try {
            switch -Regex ($request.Url.AbsolutePath) {
                '^/$' {
                    Write-FileResponse -Response $response -FilePath (Join-Path $script:PublicDir 'index.html')
                    continue
                }
                '^/app\.js$' {
                    Write-FileResponse -Response $response -FilePath (Join-Path $script:PublicDir 'app.js')
                    continue
                }
                '^/styles\.css$' {
                    Write-FileResponse -Response $response -FilePath (Join-Path $script:PublicDir 'styles.css')
                    continue
                }
                '^/api/create-payment$' {
                    if ($request.HttpMethod -ne 'POST') {
                        Write-JsonResponse -Response $response -Data @{ error = 'Method not allowed.' } -StatusCode 405
                        continue
                    }

                    $rawBody = Read-RequestBody -Request $request
                    $payload = if ([string]::IsNullOrWhiteSpace($rawBody)) { $null } else { $rawBody | ConvertFrom-Json }

                    $amount = [decimal](Get-JsonValue -Object $payload -PropertyName 'amount' -DefaultValue 0.01)
                    $currency = [string](Get-JsonValue -Object $payload -PropertyName 'currency' -DefaultValue 'USD')
                    $firstName = [string](Get-JsonValue -Object $payload -PropertyName 'firstName' -DefaultValue 'Sandbox')
                    $lastName = [string](Get-JsonValue -Object $payload -PropertyName 'lastName' -DefaultValue 'Tester')
                    $email = [string](Get-JsonValue -Object $payload -PropertyName 'email' -DefaultValue 'sandbox@example.com')
                    $phone = [string](Get-JsonValue -Object $payload -PropertyName 'phone' -DefaultValue '012345678')
                    $itemName = [string](Get-JsonValue -Object $payload -PropertyName 'itemName' -DefaultValue 'ABA Demo Payment')

                    $purchaseResponse = Invoke-PaywayMultipartPurchase -MerchantIdValue $MerchantId -ApiKeyValue $ApiKey -Payload @{
                        amount = $amount
                        currency = $currency
                        first_name = $firstName
                        last_name = $lastName
                        email = $email
                        phone = $phone
                        item_name = $itemName
                    }

                    Write-JsonResponse -Response $response -Data $purchaseResponse
                    continue
                }
                '^/api/status$' {
                    if ($request.HttpMethod -ne 'GET') {
                        Write-JsonResponse -Response $response -Data @{ error = 'Method not allowed.' } -StatusCode 405
                        continue
                    }

                    $tranId = [string]$request.QueryString['tranId']
                    if ([string]::IsNullOrWhiteSpace($tranId)) {
                        Write-JsonResponse -Response $response -Data @{ error = 'tranId is required.' } -StatusCode 400
                        continue
                    }

                    $statusResponse = Invoke-PaywayCheck -MerchantIdValue $MerchantId -ApiKeyValue $ApiKey -TranIdValue $tranId
                    Write-JsonResponse -Response $response -Data $statusResponse
                    continue
                }
                '^/health$' {
                    Write-JsonResponse -Response $response -Data @{ status = 'ok'; environment = if ($Production) { 'production' } else { 'sandbox' } }
                    continue
                }
                default {
                    Write-JsonResponse -Response $response -Data @{ error = 'Not found.' } -StatusCode 404
                    continue
                }
            }
        }
        catch {
            Write-JsonResponse -Response $response -Data @{
                error = $_.Exception.Message
            } -StatusCode 500
        }
    }
}
finally {
    if ($listener.IsListening) {
        $listener.Stop()
    }
    $listener.Close()
}
