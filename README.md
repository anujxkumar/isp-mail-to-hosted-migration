# Small-office mail migration: ISP mailboxes → own domain on a hosted mail platform

> **Use this when:** a small office (≤ 10–15 users) still uses mailboxes on an **ISP-owned domain** (or legacy POP/IMAP hosting) and is moving to **its own domain** on a hosted business mail service (Microsoft 365, Google Workspace, Zoho, etc.).
> **Platforms:** POP3/IMAP source, any hosted provider with an IMAP import tool, public DNS, Windows PowerShell 5.1+ · **Effort:** 4–8 h hands-on, spread over 1–2 weeks · **Risk:** Low–Medium
>
> **Try it:** [Interactive simulation: Challenge: mail and DNS troubleshooting](https://anujxkumar.github.io/challenge-mail.html), practise the console steps in a safe, modelled environment.

> [!NOTE]
> **In plain words:** Many small offices still use email addresses from their internet provider (like name@isp-mail.example). This guide moves them to their own domain on a proper business mail service, copies the old mail across, and forwards the old addresses so nothing gets lost.
>
> **Who it helps:** Small offices of up to about 10–15 people.  
> **What you end up with:** Professional email on your own domain, old mail copied over, and the old addresses forwarding.  
> **Real-world size:** 4–8 hours of hands-on work over 1–2 weeks.

**At a glance**

```mermaid
flowchart LR
  A["ISP mailboxes<br/>POP or IMAP"] -- "IMAP copy" --> B["Hosted mailboxes<br/>own domain"]
  C["DNS: MX, SPF,<br/>DKIM, DMARC"] --> B
  B --> D["Outlook and phones<br/>reconnected"]
  A -. "forward during<br/>transition" .-> B
```

## See it in action

[![Troubleshooting challenge: email stopped after a DNS change](https://anujxkumar.github.io/assets/shot-mail-challenge.jpg)](https://anujxkumar.github.io/challenge-mail.html)

*Troubleshooting challenge: email stopped after a DNS change. The simulation uses a fictional company (Contoso) and runs in your browser. [Try it yourself](https://anujxkumar.github.io/challenge-mail.html) (free, no sign-up).*

## Contents
- [Repository contents](#repository-contents)
- [1. Overview & scope](#1-overview--scope)
- [2. Review / discovery](#2-review--discovery)
- [3. Planning](#3-planning)
- [4. Deployment / configuration](#4-deployment--configuration)
- [5. Validation & testing](#5-validation--testing)
- [6. Rollback](#6-rollback)
- [7. Findings & exceptions](#7-findings--exceptions)
- [8. Lessons learned](#8-lessons-learned)
- [References](#references)

## Repository contents
| Path | What it is |
|---|---|
| [`scripts/Test-MailDns.ps1`](scripts/Test-MailDns.ps1) | Checks NS, MX, SPF, DMARC, DKIM selectors and autodiscover for a domain; compares MX against the expected provider; can export to CSV for before/after evidence |
| [`scripts/Test-ImapLogin.ps1`](scripts/Test-ImapLogin.ps1) | Tests TLS reachability of IMAP/POP/SMTP hostnames and (optionally) an IMAP login, so you know which ISP hostname actually works before starting imports |
| [`templates/per-user-checklist.csv`](templates/per-user-checklist.csv) | One row per user: source protocol, data location, mailbox created, import status, devices, forwarding, external logins |
| [`templates/dns-change-record.md`](templates/dns-change-record.md) | Before/after DNS record sheet with TTLs and rollback values |
| [`templates/user-communication.md`](templates/user-communication.md) | Announcement, cutover-day and "update your logins" messages |
| [`docs/troubleshooting.md`](docs/troubleshooting.md) | Common failures (import auth errors, duplicate items, SPF fails, forwarding loops) and fixes |

---

## 1. Overview & scope
- The office **does not control DNS** for the ISP domain (`@isp-mail.example`). The old addresses can only be **forwarded**, never moved by MX.
- The new domain (`contoso.com`) gets a clean setup on the hosted provider: mailboxes, MX, SPF, DKIM, DMARC.
- Mail history is copied with the provider's **IMAP import** tool, or from local PST/mbox data when mail lives only on the PC.

**Out of scope:** keeping the ISP addresses as send-as identities long term (most ISPs block relaying for other domains).

---

## 2. Review / discovery
Fill in [`templates/per-user-checklist.csv`](templates/per-user-checklist.csv) during discovery.

| Check | How | Why it matters |
|---|---|---|
| POP or IMAP on each device? | Account settings in Outlook / Mail / phone | **POP with "delete from server"** means the PC holds the only copy, so IMAP import will find an empty mailbox |
| Source hostnames and ports | ISP support pages; then `.\scripts\Test-ImapLogin.ps1 -Server imap.isp-mail.example` | ISPs often document two hostnames; only one may still authenticate |
| Mailbox sizes and quota | ISP webmail or client folder sizes | Import speed and provider plan sizing |
| Who hosts DNS for the new domain? | `.\scripts\Test-MailDns.ps1 -Domain contoso.com` (shows NS) | You need a login to that DNS host before cutover |
| Is the new domain already used for mail? | Same script: existing MX/SPF | Avoid breaking a website contact form or another sender |
| Other senders for the domain | Website forms, copiers (scan-to-email), CRM, invoicing tool | Each needs to be in SPF or switched to authenticated SMTP |
| External accounts tied to old addresses | Ask each user: banks, suppliers, government portals, Apple/Google IDs | The hidden work; list it early |

---

## 3. Planning
1. **Provider plan and licences** for every user (and shared addresses such as `info@`; use shared mailboxes or groups where the provider supports it).
2. **Order of work:** create all mailboxes → first import pass → DNS cutover → delta import → forwarding → clients.
3. **TTL:** lower the new domain's MX TTL to 300 s **24–48 h before** the cutover. Record the old values in [`templates/dns-change-record.md`](templates/dns-change-record.md).
4. **Forwarding window:** 60–90 days on the ISP addresses, then an auto-reply notice, then closure.
5. **Communication:** send the announcement (template) one week before; cutover-day message on the day.
6. **Credentials:** users' ISP passwords are needed for IMAP import. Have users type them into the import tool themselves, or reset them and change again afterwards; never keep them in the checklist.

---

## 4. Deployment / configuration

### 4.1 Provider setup
1. Add `contoso.com` to the provider and create the **verification TXT** record.
2. Create all mailboxes (and aliases such as `info@`, `accounts@`).
3. Do **not** change MX yet. New mailboxes can't receive external mail, but users see no change.

### 4.2 First import pass (before cutover)
- Use the provider's IMAP import per user: host `imap.isp-mail.example`, port **993**, SSL/TLS, username (often the full address), password.
- For **POP users**: export from the PC (Outlook → PST; other clients → mbox) and use the provider's PST/mbox import, or connect the PC client to both accounts and drag folders.
- Record item counts per folder (source vs target) in the checklist.

### 4.3 DNS cutover (new domain only)
| Record | Value (example) | Notes |
|---|---|---|
| MX | provider's MX host, priority 0/10 | Remove any old MX for this domain |
| SPF (TXT) | `v=spf1 include:<provider-spf> -all` | Add other senders (website, copier relay) **before** `-all`; only **one** SPF record per domain |
| DKIM | provider CNAMEs or TXT | Enable signing in the provider portal **after** the records resolve |
| DMARC (TXT `_dmarc`) | `v=DMARC1; p=none; rua=mailto:dmarc@contoso.com` | Move to `quarantine` after 2–4 weeks of clean reports |
| Autodiscover / client setup | provider's CNAME (if any) | Simplifies phone and Outlook setup |

Verify with:
```powershell
.\scripts\Test-MailDns.ps1 -Domain contoso.com -ExpectedMx 'mail.protection.outlook.com' -DkimSelectors selector1,selector2 -ExportCsv .\dns-after.csv
```

### 4.4 Delta import
Run the import again (most tools skip duplicates) to catch mail that arrived at the old mailboxes during the change.

### 4.5 Forwarding from ISP addresses
- ISP portal or support ticket: `user@isp-mail.example` → `user@contoso.com`. Keep a copy on the ISP server if offered (safety net).
- Test from an external account; check for loops (the new mailbox must **not** forward back).

### 4.6 Clients and devices
- Add the new account on every PC and phone; leave the old account in place read-only for the forwarding window, then remove it.
- Recreate signatures, rules and the address book (export contacts from the old client as CSV/vCard if the import tool doesn't copy contacts).

### 4.7 Update everything that uses the old address
Website, letterhead, business cards, online listings, bank and supplier accounts, government portals, app store IDs. Track per user in the checklist.

---

## 5. Validation & testing
| Test | Expected |
|---|---|
| External → `user@contoso.com` | Delivered to the new mailbox |
| `user@contoso.com` → external (Gmail/Outlook.com) | Delivered; headers show **SPF pass, DKIM pass, DMARC pass** |
| External → `user@isp-mail.example` | Forwarded and delivered to the new mailbox |
| Reply from the new mailbox | Comes from the new address, not the old |
| Folder and item counts | Match the source (spot-check the largest folders) |
| Phone and PC | Send/receive on every device listed in the checklist |
| Website contact form / copier scan-to-email | Delivered, not in junk |

---

## 6. Rollback
- **Before MX change:** nothing has changed for users; stop here.
- **After MX change:** restore the old MX/SPF values from [`templates/dns-change-record.md`](templates/dns-change-record.md). Mail that arrived at the new provider stays there; run a reverse export if needed.
- Forwarding on the ISP side can be removed at any time from the ISP portal.

---

## 7. Findings & exceptions
| # | Finding | Action |
|---|---|---|
| F1 | The ISP documented two IMAP hostnames; only one still accepted logins | Tested both with `Test-ImapLogin.ps1`; used the working one for all imports |
| F2 | The office can't change DNS for the ISP domain | Forwarding only; no MX move possible for the old addresses |
| F3 | Some users were on POP with "delete from server" | Their IMAP mailbox was nearly empty; imported from the PC instead |
| F4 | The website's contact form sent as `info@contoso.com` from the web host | Added the web host to SPF before setting `-all` |
| F5 | Contacts were not copied by the IMAP import | Exported contacts from each client as CSV and imported them separately |

---

## 8. Lessons learned
1. Ask **"POP or IMAP?"** first. It decides where the data actually is.
2. Create every mailbox and run the first import **before** touching MX; the cutover then takes minutes.
3. Only one SPF record per domain. Merge every sender into it.
4. External logins tied to the old address (banks, suppliers, portals) are most of the work for users. List them during discovery.
5. Keep forwarding long enough (60–90 days) and finish with an auto-reply, not a sudden closure.


---

## Symptoms and error messages this guide helps with

If you searched for one of these, you're in the right place:

- **Emails bounce after changing the MX record**: Wrong or mistyped MX, or the new service doesn't accept the domain yet.
- **Emails go to spam after moving email provider**: SPF, DKIM and DMARC records missing or wrong.
- **Migrate POP or IMAP mailboxes from an ISP to a hosted mail platform**: IMAP migration steps.
- **How long does an MX record change take?**: DNS TTL and cutover timing.

## References
**Microsoft 365 / Exchange Online**
- [Migrate other types of IMAP mailboxes to Microsoft 365](https://learn.microsoft.com/exchange/mailbox-migration/migrating-imap-mailboxes/migrate-other-types-of-imap-mailboxes)
- [Add a domain to Microsoft 365](https://learn.microsoft.com/microsoft-365/admin/setup/add-domain)
- [Set up SPF to identify valid email sources](https://learn.microsoft.com/defender-office-365/email-authentication-spf-configure)
- [Set up DKIM to sign mail from your domain](https://learn.microsoft.com/defender-office-365/email-authentication-dkim-configure)
- [Set up DMARC to validate the From address](https://learn.microsoft.com/defender-office-365/email-authentication-dmarc-configure)
- [Import PST files to Microsoft 365 (overview)](https://learn.microsoft.com/purview/pst-import-overview)
- [Shared mailboxes in Exchange Online](https://learn.microsoft.com/exchange/collaboration-exo/shared-mailboxes)

**Google Workspace (if that is the target)**
- [Import email with the data import tool](https://knowledge.workspace.google.com/admin/migrate/import-email-with-the-data-import-tool)
- [Set up MX records for Google Workspace](https://knowledge.workspace.google.com/admin/domains/set-up-mx-records-for-google-workspace)

**DNS tooling and standards**
- [Resolve-DnsName (Windows PowerShell)](https://learn.microsoft.com/powershell/module/dnsclient/resolve-dnsname)
- [RFC 7208: Sender Policy Framework (SPF)](https://datatracker.ietf.org/doc/html/rfc7208)
- [RFC 7489: DMARC](https://datatracker.ietf.org/doc/html/rfc7489)

> Sanitized from real projects: domains, hostnames and names are placeholders (`contoso.com`, `isp-mail.example`). The scripts have not been run against every provider; test them in your environment first.
