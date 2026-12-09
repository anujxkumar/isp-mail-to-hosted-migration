<#
.SYNOPSIS
    Checks the mail-related DNS records for a domain (NS, MX, SPF, DMARC, DKIM, autodiscover).

.DESCRIPTION
    Read-only. Uses Resolve-DnsName (Windows) against a public resolver so results are not
    affected by internal split-DNS. Use it during discovery ("who hosts DNS, what MX exists?"),
    right after the cutover, and as close-out evidence (-ExportCsv).

.PARAMETER Domain
    The domain to check, e.g. contoso.com.

.PARAMETER ExpectedMx
    Optional. A substring the MX host should contain after cutover
    (e.g. 'mail.protection.outlook.com', 'google.com', 'zoho').

.PARAMETER DkimSelectors
    Optional. DKIM selectors to look up (e.g. selector1, selector2, google, zmail).

.PARAMETER Server
    DNS server to query. Default 1.1.1.1.

.PARAMETER ExportCsv
    Optional path; writes all results to CSV.

.EXAMPLE
    .\Test-MailDns.ps1 -Domain contoso.com
.EXAMPLE
    .\Test-MailDns.ps1 -Domain contoso.com -ExpectedMx 'mail.protection.outlook.com' -DkimSelectors selector1,selector2 -ExportCsv .\dns-after.csv
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Domain,
    [string]$ExpectedMx,
    [string[]]$DkimSelectors = @(),
    [string]$Server = '1.1.1.1',
    [string]$ExportCsv
)

$results = New-Object System.Collections.Generic.List[object]

function Add-Result {
    param([string]$Check, [string]$Name, [string]$Value, [string]$Status, [string]$Note = '')
    $results.Add([pscustomobject]@{
        Check = $Check; Name = $Name; Value = $Value; Status = $Status; Note = $Note
    })
}

function Get-Records {
    param([string]$Name, [string]$Type)
    try {
        Resolve-DnsName -Name $Name -Type $Type -Server $Server -DnsOnly -ErrorAction Stop |
            Where-Object { $_.Type -eq $Type }
    } catch {
        @()
    }
}

# NS: who hosts DNS
$ns = Get-Records -Name $Domain -Type NS
if ($ns) {
    foreach ($r in $ns) { Add-Result 'NS' $Domain $r.NameHost 'INFO' 'DNS host; you need a login here for the cutover' }
} else {
    Add-Result 'NS' $Domain '' 'FAIL' 'No NS records found; check the domain name'
}

# MX
$mx = Get-Records -Name $Domain -Type MX
if (-not $mx) {
    Add-Result 'MX' $Domain '' 'WARN' 'No MX record; the domain cannot receive mail'
} else {
    foreach ($r in ($mx | Sort-Object Preference)) {
        $status = 'INFO'; $note = ''
        if ($ExpectedMx) {
            if ($r.NameExchange -like "*$ExpectedMx*") { $status = 'PASS' }
            else { $status = 'WARN'; $note = "Does not match expected '$ExpectedMx'" }
        }
        Add-Result 'MX' $Domain ("{0} {1}" -f $r.Preference, $r.NameExchange) $status $note
    }
    $mxTtl = ($mx | Select-Object -First 1).TTL
    Add-Result 'MX TTL' $Domain "$mxTtl" 'INFO' 'Lower to 300 s 24-48 h before cutover (resolver may show remaining TTL)'
}

# SPF
$txt = Get-Records -Name $Domain -Type TXT
$spf = @($txt | ForEach-Object { ($_.Strings -join '') } | Where-Object { $_ -match '^v=spf1' })
switch ($spf.Count) {
    0 { Add-Result 'SPF' $Domain '' 'WARN' 'No SPF record' }
    1 {
        $v = $spf[0]; $status = 'PASS'; $note = ''
        if ($v -match '\+all') { $status = 'FAIL'; $note = '+all lets anyone send as this domain' }
        elseif ($v -match '\?all') { $status = 'WARN'; $note = '?all is neutral; prefer ~all or -all' }
        # Count top-level mechanisms that cost a DNS lookup (nested includes are not followed)
        $lookups = @($v -split '\s+' | Where-Object { $_ -match '^[+\-~?]?(include:|a$|a:|a/|mx$|mx:|mx/|ptr|exists:|redirect=)' }).Count
        if ($lookups -gt 10) { $status = 'FAIL'; $note = "$lookups DNS-lookup mechanisms (limit is 10)" }
        Add-Result 'SPF' $Domain $v $status $note
    }
    default { Add-Result 'SPF' $Domain ($spf -join ' | ') 'FAIL' 'More than one SPF record; merge them into one' }
}

# Verification TXT records (informational)
$txt | ForEach-Object { ($_.Strings -join '') } |
    Where-Object { $_ -notmatch '^v=spf1' } |
    ForEach-Object { Add-Result 'TXT' $Domain $_ 'INFO' }

# DMARC
$dmarc = Get-Records -Name "_dmarc.$Domain" -Type TXT | ForEach-Object { ($_.Strings -join '') } | Where-Object { $_ -match '^v=DMARC1' }
if ($dmarc) {
    $policy = if ($dmarc -match 'p=(\w+)') { $Matches[1] } else { '?' }
    $note = if ($policy -eq 'none') { 'Monitoring only; plan to move to quarantine' } else { '' }
    Add-Result 'DMARC' "_dmarc.$Domain" ($dmarc -join ' ') 'PASS' $note
} else {
    Add-Result 'DMARC' "_dmarc.$Domain" '' 'WARN' 'No DMARC record'
}

# DKIM
foreach ($sel in $DkimSelectors) {
    $name = "$sel._domainkey.$Domain"
    $cname = Get-Records -Name $name -Type CNAME
    $dkimTxt = Get-Records -Name $name -Type TXT
    if ($cname) {
        Add-Result 'DKIM' $name ("CNAME -> " + $cname[0].NameHost) 'PASS'
    } elseif ($dkimTxt) {
        $v = ($dkimTxt[0].Strings -join '')
        Add-Result 'DKIM' $name ($v.Substring(0, [Math]::Min(60, $v.Length)) + '...') 'PASS'
    } else {
        Add-Result 'DKIM' $name '' 'WARN' 'Selector not found'
    }
}

# Autodiscover
$ad = Get-Records -Name "autodiscover.$Domain" -Type CNAME
if ($ad) { Add-Result 'Autodiscover' "autodiscover.$Domain" $ad[0].NameHost 'INFO' }
else { Add-Result 'Autodiscover' "autodiscover.$Domain" '' 'INFO' 'No CNAME (only needed by some providers)' }

$results | Format-Table -AutoSize -Wrap

if ($ExportCsv) {
    $results | Export-Csv -Path $ExportCsv -NoTypeInformation -Encoding UTF8
    Write-Host "Saved to $ExportCsv"
}
