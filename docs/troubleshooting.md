# Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| IMAP import fails with "authentication failed" though webmail works | Wrong hostname (ISP has an old and a new one), username format (full address vs local part), or IMAP disabled on the ISP account | Run `scripts/Test-ImapLogin.ps1` against each hostname with `-Credential`; try the full address as username; enable IMAP in the ISP portal |
| Import finishes but the target mailbox is nearly empty | User was on **POP with delete from server**: the mail is only on the PC | Import from the PC's PST/mbox, or attach both accounts in the client and copy folders |
| Duplicate items after the delta import | The import tool doesn't de-duplicate, or the first pass was restarted under a different job | Use one job per user and re-run the same job; otherwise de-duplicate with the provider's tools before users notice |
| Some folders missing | Folder names with special characters or very deep nesting; "Sent" mapped to a different name | Check the tool's folder mapping; rename the source folder and re-run |
| Contacts and calendar not copied | IMAP only carries mail | Export contacts (CSV/vCard) and calendar (ICS) from the client and import them separately |
| Outbound mail lands in recipients' junk | SPF missing a sender, DKIM not enabled, or DMARC fails alignment | Run `scripts/Test-MailDns.ps1`; check message headers for `spf=`, `dkim=`, `dmarc=`; enable DKIM signing in the provider after the records resolve |
| SPF "permerror" | Two SPF records, or more than 10 DNS lookups | Merge into a single record; replace nested includes with fewer mechanisms |
| Website contact form mail rejected after cutover | Web host not in SPF with `-all` | Add the web host's include/IP to SPF, or switch the form to authenticated SMTP through the provider |
| Mail to the old address loops or bounces | Forwarding set on both sides (new mailbox forwarding back) | Remove forwarding on the new mailbox; keep only ISP → new |
| Mail still arriving at the old provider after MX change | Resolvers caching the old MX (TTL not lowered in time) | Wait out the old TTL; run the delta import again afterwards |
| Phone keeps asking for the password | The old account's password changed or was removed at the ISP | Remove the old account from the phone once the forwarding window starts |
