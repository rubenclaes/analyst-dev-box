# Prints, as PEM, the root certificates Windows trusts that your organisation (or you) added, such as
# the certificate of a company proxy like Zscaler or Netskope. Used by: dataden certs
# Skips the public roots from Microsoft's root program (AuthRoot), Microsoft's own roots and expired ones.
$ErrorActionPreference = 'Stop'
$public = @{}
Get-ChildItem Cert:\LocalMachine\AuthRoot | ForEach-Object { $public[$_.Thumbprint] = $true }
$now = Get-Date
Get-ChildItem Cert:\CurrentUser\Root, Cert:\LocalMachine\Root |
    Where-Object { -not $public.ContainsKey($_.Thumbprint) -and $_.NotAfter -gt $now -and $_.Subject -notmatch 'Microsoft' } |
    Sort-Object Thumbprint -Unique |
    ForEach-Object {
        '-----BEGIN CERTIFICATE-----'
        [Convert]::ToBase64String($_.RawData, 'InsertLineBreaks')
        '-----END CERTIFICATE-----'
    }
