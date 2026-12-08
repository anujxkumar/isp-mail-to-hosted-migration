<#
.SYNOPSIS
    Tests TLS reachability of mail hostnames and, optionally, an IMAP login.

.DESCRIPTION
    ISPs often document more than one hostname (old and new). Run this before starting
    imports to find the one that actually answers and authenticates.

    Without -Credential the script only opens a TLS connection and reads the server greeting
    (no login). With -Credential it sends an IMAP LOGIN over TLS, reports OK/NO, then LOGOUT.
    The password is used only in memory and is never written to output.

.PARAMETER Server
    One or more hostnames, e.g. imap.isp-mail.example, mail.isp-mail.example.

.PARAMETER Port
    Ports to test. Default: 993 (IMAPS), 995 (POP3S), 465 (SMTPS).

.PARAMETER Credential
    Optional. A PSCredential for the IMAP login test (port 993 only).

.EXAMPLE
    .\Test-ImapLogin.ps1 -Server imap.isp-mail.example, mail.isp-mail.example
.EXAMPLE
    .\Test-ImapLogin.ps1 -Server imap.isp-mail.example -Port 993 -Credential (Get-Credential user@isp-mail.example)
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string[]]$Server,
    [int[]]$Port = @(993, 995, 465),
    [pscredential]$Credential,
    [int]$TimeoutMs = 8000
)

function Read-Line {
    param($Reader)
    try { return $Reader.ReadLine() } catch { return $null }
}

$out = foreach ($h in $Server) {
    foreach ($p in $Port) {
        $row = [ordered]@{ Server = $h; Port = $p; Tls = ''; Certificate = ''; Greeting = ''; Login = 'not tested' }
        $client = New-Object System.Net.Sockets.TcpClient
        try {
            $iar = $client.BeginConnect($h, $p, $null, $null)
            if (-not $iar.AsyncWaitHandle.WaitOne($TimeoutMs)) { throw "Timeout connecting" }
            $client.EndConnect($iar)

            $ssl = New-Object System.Net.Security.SslStream($client.GetStream(), $false)
            $ssl.ReadTimeout = $TimeoutMs; $ssl.WriteTimeout = $TimeoutMs
            $ssl.AuthenticateAsClient($h)
            $row.Tls = $ssl.SslProtocol.ToString()
            $cert = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2($ssl.RemoteCertificate)
            $row.Certificate = "{0} (expires {1:yyyy-MM-dd})" -f $cert.GetNameInfo('SimpleName', $false), $cert.NotAfter

            $reader = New-Object System.IO.StreamReader($ssl)
            $writer = New-Object System.IO.StreamWriter($ssl); $writer.AutoFlush = $true
            $row.Greeting = (Read-Line $reader)

            if ($Credential -and $p -eq 993) {
                $user = $Credential.UserName
                $plain = $Credential.GetNetworkCredential().Password
                # IMAP quoted strings: escape backslash and double quote
                $qUser = $user -replace '\\', '\\' -replace '"', '\"'
                $qPass = $plain -replace '\\', '\\' -replace '"', '\"'
                $writer.WriteLine("a1 LOGIN `"$qUser`" `"$qPass`"")
                $plain = $null; $qPass = $null
                $line = $null
                for ($i = 0; $i -lt 20; $i++) {
                    $line = Read-Line $reader
                    if ($null -eq $line -or $line -like 'a1 *') { break }
                }
                $row.Login = if ($line -like 'a1 OK*') { 'OK' } elseif ($line) { 'FAILED: ' + $line.Substring(3) } else { 'no response' }
                $writer.WriteLine('a2 LOGOUT')
            }
        } catch {
            if (-not $row.Tls) { $row.Tls = 'FAILED' }
            $row.Greeting = $_.Exception.Message
        } finally {
            $client.Close()
        }
        [pscustomobject]$row
    }
}

$out | Format-Table -AutoSize -Wrap
