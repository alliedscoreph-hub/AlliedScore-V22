-- Run once in a NEW Supabase project. No public client data.
create table public.companies(id uuid primary key default gen_random_uuid(), name text not null);
create table public.staff(user_id uuid references auth.users on delete cascade, company_id uuid references companies on delete cascade, role text not null check(role in ('admin','team')), primary key(user_id,company_id));
create table public.clients(id uuid primary key default gen_random_uuid(), company_id uuid not null references companies, user_id uuid unique references auth.users, name text not null, email text, phone text, address text, service text, notes text default '', crp_link text default '', last_crp date, status text default 'Pending review');
create table public.intake(client_id uuid primary key references clients on delete cascade, name text not null, phone text, address text, service text, submitted_at timestamptz default now());
create table public.documents(id uuid primary key default gen_random_uuid(), client_id uuid not null references clients on delete cascade, kind text not null check(kind in ('ID','Proof of address','Credit report','Signed agreement')), path text unique not null, created_at timestamptz default now());
create table public.disputes(id uuid primary key default gen_random_uuid(), client_id uuid not null references clients on delete cascade, bureau text not null, account text not null, reason text, status text default 'Review', created_at timestamptz default now());
create table public.crp_history(id uuid primary key default gen_random_uuid(), client_id uuid not null references clients on delete cascade, completed date not null, notes text, actor uuid references auth.users, created_at timestamptz default now());
create table public.agreement_versions(id uuid primary key default gen_random_uuid(), company_id uuid references companies not null, body text not null, version text not null, active boolean default false);
create table public.signatures(id uuid primary key default gen_random_uuid(), client_id uuid references clients not null, agreement_id uuid references agreement_versions not null, signer text not null, signed_at timestamptz default now(), unique(client_id,agreement_id));
create function public.is_staff(cid uuid) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.staff where user_id=auth.uid() and company_id=cid) $$;
create function public.can_staff_client(cid uuid) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.clients c join public.staff s on s.company_id=c.company_id where c.id=cid and s.user_id=auth.uid()) $$;
create function public.owns_client(cid uuid) returns boolean language sql stable security definer set search_path='' as $$ select exists(select 1 from public.clients where id=cid and user_id=auth.uid()) $$;
create function public.can_read_client(cid uuid) returns boolean language sql stable security definer set search_path='' as $$ select public.owns_client(cid) or public.can_staff_client(cid) $$;
create function public.can_read_company(cid uuid) returns boolean language sql stable security definer set search_path='' as $$ select public.is_staff(cid) or exists(select 1 from public.clients where company_id=cid and user_id=auth.uid()) $$;
-- Explicit privileges, then row-level security.
revoke all on public.companies,public.staff,public.clients,public.intake,public.documents,public.disputes,public.crp_history,public.agreement_versions,public.signatures from anon,authenticated;
grant select on public.companies,public.staff,public.clients,public.intake,public.documents,public.disputes,public.crp_history,public.agreement_versions,public.signatures to authenticated;
grant insert,update on public.clients,public.intake,public.disputes to authenticated;
grant insert on public.documents to authenticated;
alter table companies enable row level security; alter table staff enable row level security; alter table clients enable row level security; alter table intake enable row level security; alter table documents enable row level security; alter table disputes enable row level security; alter table crp_history enable row level security; alter table agreement_versions enable row level security; alter table signatures enable row level security;
create policy company_read on companies for select to authenticated using(public.can_read_company(id));
create policy staff_self on staff for select to authenticated using(user_id=auth.uid());
create policy client_read on clients for select to authenticated using(public.can_read_client(id));
create policy client_insert on clients for insert to authenticated with check(public.is_staff(company_id));
create policy client_update on clients for update to authenticated using(public.is_staff(company_id)) with check(public.is_staff(company_id));
create policy intake_read on intake for select to authenticated using(public.can_read_client(client_id));
create policy intake_insert on intake for insert to authenticated with check(public.owns_client(client_id));
create policy intake_update on intake for update to authenticated using(public.owns_client(client_id)) with check(public.owns_client(client_id));
create policy doc_read on documents for select to authenticated using(public.can_read_client(client_id));
create policy doc_insert on documents for insert to authenticated with check(public.can_read_client(client_id) and split_part(path,'/',1)=client_id::text);
create policy dispute_read on disputes for select to authenticated using(public.can_read_client(client_id));
create policy dispute_insert on disputes for insert to authenticated with check(public.can_staff_client(client_id));
create policy dispute_update on disputes for update to authenticated using(public.can_staff_client(client_id)) with check(public.can_staff_client(client_id));
create policy history_read on crp_history for select to authenticated using(public.can_read_client(client_id));
create policy agreement_read on agreement_versions for select to authenticated using(public.can_read_company(company_id));
create policy signature_read on signatures for select to authenticated using(public.can_read_client(client_id));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('client-private','client-private',false,10485760,array['application/pdf','image/jpeg','image/png']);
create policy private_upload on storage.objects for insert to authenticated with check(bucket_id='client-private' and exists(select 1 from public.clients c where c.id::text=(storage.foldername(name))[1] and public.can_read_client(c.id)));
create policy private_read on storage.objects for select to authenticated using(bucket_id='client-private' and exists(select 1 from public.clients c where c.id::text=(storage.foldername(name))[1] and public.can_read_client(c.id)));
create function public.complete_crp(cid uuid) returns void language plpgsql security definer set search_path='' as $$ declare c public.clients; d date := (now() at time zone 'UTC')::date; begin if not public.can_staff_client(cid) then raise exception 'Access denied'; end if; select * into c from public.clients where id=cid for update; if c.last_crp=d then raise exception 'Already completed today'; end if; insert into public.crp_history(client_id,completed,notes,actor) values(cid,d,c.notes,auth.uid()); update public.clients set last_crp=d where id=cid; end $$;
create function public.sign_agreement(cid uuid, aid uuid, signer_name text) returns void language plpgsql security definer set search_path='' as $$ begin if not public.owns_client(cid) or length(trim(signer_name))<2 or not exists(select 1 from public.agreement_versions a join public.clients c on c.company_id=a.company_id where a.id=aid and c.id=cid and a.active) then raise exception 'Invalid signature request'; end if; insert into public.signatures(client_id,agreement_id,signer) values(cid,aid,trim(signer_name)); end $$;
revoke execute on function public.complete_crp(uuid),public.sign_agreement(uuid,uuid,text) from public,anon;
grant execute on function public.complete_crp(uuid),public.sign_agreement(uuid,uuid,text) to authenticated;
-- Staff-only internal notes must not be exposed to client SELECT.
-- Keep notes in this starter client-visible; never enter internal or confidential staff notes here.
