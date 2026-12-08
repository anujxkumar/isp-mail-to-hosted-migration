# DNS change record: contoso.com mail cutover

| Item | Value |
|---|---|
| Domain | contoso.com |
| DNS host (NS) | |
| Change window | YYYY-MM-DD HH:MM (local) |
| TTL lowered to 300 s on | YYYY-MM-DD (24–48 h before the window) |
| Performed by | |
| Evidence | `dns-before.csv`, `dns-after.csv` from `scripts/Test-MailDns.ps1` |

## Records

| Type | Name | Before (rollback value) | After | TTL before | TTL after | Done |
|---|---|---|---|---|---|---|
| MX | @ | | `<provider MX host>` (priority 0) | | 3600 | ☐ |
| TXT (SPF) | @ | | `v=spf1 include:<provider-spf> -all` | | 3600 | ☐ |
| TXT (verification) | @ | n/a | `<provider verification string>` | | 3600 | ☐ |
| CNAME (DKIM) | `<selector1>._domainkey` | n/a | `<provider value>` | | 3600 | ☐ |
| CNAME (DKIM) | `<selector2>._domainkey` | n/a | `<provider value>` | | 3600 | ☐ |
| TXT (DMARC) | `_dmarc` | | `v=DMARC1; p=none; rua=mailto:dmarc@contoso.com` | | 3600 | ☐ |
| CNAME | autodiscover | | `<provider value, if any>` | | 3600 | ☐ |

## Other senders included in SPF
| Sender | Mechanism added | Tested |
|---|---|---|
| Website contact form (web host) | | ☐ |
| Copier / scan-to-email | | ☐ |
| Invoicing / CRM tool | | ☐ |

## Rollback
1. Restore the MX and SPF "Before" values above.
2. Leave the verification, DKIM and DMARC records (they do no harm).
3. Mail delivered to the new provider in the meantime stays there; export it if needed.

## Follow-up
- [ ] Raise TTLs back to 3600 after 48 h of stable mail flow.
- [ ] Review DMARC reports after 2–4 weeks; move to `p=quarantine`.
