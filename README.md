# AlliedScore V2 — staging starter

## Deploy
1. Create a new Supabase project. In SQL Editor run schema.sql once. Do not run against existing production data. Disable public signups in Auth settings; use invited test users. Set Site URL and redirect allowlist to your HTTPS GitHub Pages URL.
2. In Authentication > Users create/invite a test admin, team member and client. Copy UUIDs. Run SQL below with actual UUIDs. Use separate test accounts.
3. In config.js replace URL and publishable/anon key from Supabase project settings. NEVER use service_role or secret keys in GitHub. Replace business email placeholder.
4. Upload index.html, style.css, app.js, config.js to a GitHub repository root. Enable Pages > Deploy from branch > main > root. Do not upload client documents. schema.sql and this guide can remain offline. legacy-demo.html is an archived standalone V1, not linked or migrated; use fictional data only.
5. Sign in with test admin, add a client, then link invited client UUID using SQL. Client can sign in, submit intake, upload files, see disputes and CRP history. Staff can manage case and CRP. Team currently has company-wide access, not assigned-client access; admin/team provisioning is manual via SQL. No self-service registration.

```sql
insert into companies(name) values ('AlliedScore') returning id;
insert into staff(user_id,company_id,role) values ('ADMIN_UUID','COMPANY_UUID','admin');
insert into staff(user_id,company_id,role) values ('TEAM_UUID','COMPANY_UUID','team');
update clients set user_id='CLIENT_AUTH_UUID' where id='CLIENT_RECORD_UUID' and company_id='COMPANY_UUID';
```
Repeat for each company. Never assign one client login to multiple records in this version. Notes and CRP links are client-visible. Use access-restricted CRP links. No full SSN, account numbers, or monitoring passwords.

## Agreement
Draft worksheet is NOT ready to sign. After legal review, implement separate disclosures, cancellation, consent, downloadable signed copies, immutable versioning and audit trail. Prefer established e-sign provider. The starter supports recording a typed signature against an active version, but no active agreement is seeded. Do not enable real signing before review. For staging only, insert fictional text using SQL: `insert into agreement_versions(company_id,body,version,active) values ('COMPANY_UUID','TEST ONLY — not a contract','test-1',true);` Never edit a signed version; create a new one. 

## IdentityIQ
No API credentials or provider partnership supplied. Manual PDF uploads work after setup. Obtain written provider authorization, integration docs, and consumer consent; implement server-side token exchange and import, never browser secrets or credential scraping.

## CRP
30 calendar days from last completion; UTC date convention. Complete button records history atomically and prevents duplicate completion on same UTC day. Initial date can be set by staff. No scheduled email reminders. Existing V1 archived; no migration. 

## Before real data
This is a staging implementation, not a security-certified service. Test row-level policies using two companies, two clients, anonymous requests and staff accounts; verify unauthorized reads/writes and storage paths fail. Test upload, download expiry, sign-out, duplicate CRP, and agreement signing. Staff MFA, assignment-level authorization, immutable audit logging, malware scanning, retention/deletion, backup/restore, rate limits, incident response, accessibility, privacy notice, signed-copy delivery, cancellation workflow and legal review remain launch blockers. Configure Auth email delivery and password reset flow; invitations/password setup currently managed by project operator. Pin and audit CDN dependency before launch. Do not use real IDs or reports until security and compliance review. No live Supabase project was available for integration testing. Browser JS syntax checked only.
