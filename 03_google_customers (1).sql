-- سوق العاشر: تسجيل دخول العميل بحساب جوجل (اختياري) وربطه بملف العميل
-- إضافات + تعديل دالتين (cust_by_token و customer_remember) بدون حذف أي بيانات.
-- الشراء كزائر وملف الجهاز وتأكيد الواتساب كلهم يفضلوا شغالين زي ما هما.
-- كله داخل transaction واحدة: لو حصل أي خطأ مفيش حاجة بتتغير.
begin;

-- ملف العميل ممكن يبقى بحساب جوجل بدون رقم تليفون (الرقم بيتأكد بواتساب لما يطلب)
alter table public.customers alter column phone drop not null;
alter table public.customers add column if not exists auth_user_id uuid unique references auth.users(id) on delete set null;

-- 1) أي دالة بتستخدم cust_by_token تشتغل كمان لحساب جوجل (لما مفيش توكن جهاز صالح)
create or replace function public.cust_by_token(p_token text) returns uuid
language plpgsql security definer set search_path to 'public' as $$
declare v uuid;
begin
  if p_token is not null and length(p_token)>=20 then
    select customer_id into v from customer_devices where token_hash=cust_token_hash(p_token);
    if found then
      update customer_devices set last_seen=now() where token_hash=cust_token_hash(p_token);
      return v;
    end if;
  end if;
  if auth.uid() is not null then
    select id into v from customers where auth_user_id=auth.uid();
    return v;
  end if;
  return null;
end $$;

-- 2) إنشاء ملف لعميل جوجل لو مش موجود
create or replace function public.customer_google_login() returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare u uuid:=auth.uid(); v uuid; nm text;
begin
  if u is null then return jsonb_build_object('ok',false,'error','not_logged_in'); end if;
  select id into v from customers where auth_user_id=u;
  if v is null then
    select coalesce(nullif(trim(raw_user_meta_data->>'full_name'),''), nullif(trim(raw_user_meta_data->>'name'),''),
                    nullif(split_part(coalesce(email,''),'@',1),''), 'عميل') into nm from auth.users where id=u;
    insert into customers(phone,name,auth_user_id) values(null,left(coalesce(nm,'عميل'),80),u) on conflict (auth_user_id) do nothing;
  end if;
  return jsonb_build_object('ok',true);
end $$;

-- 3) ربط ملف الجهاز (اللي معاه توكن صالح) بحساب جوجل، ودمج بياناته في ملف جوجل
create or replace function public.customer_google_link(p_token text) returns jsonb
language plpgsql security definer set search_path to 'public' as $$
declare u uuid:=auth.uid(); d uuid; g uuid; dphone text;
begin
  if u is null then return jsonb_build_object('ok',false,'error','not_logged_in'); end if;
  if p_token is null or length(p_token)<20 then return jsonb_build_object('ok',true,'linked',false); end if;
  select customer_id into d from customer_devices where token_hash=cust_token_hash(p_token);
  if d is null then return jsonb_build_object('ok',true,'linked',false); end if;
  select id into g from customers where auth_user_id=u;
  if g is not null and g=d then return jsonb_build_object('ok',true,'linked',true); end if;
  if exists(select 1 from customers where id=d and auth_user_id is not null) then
    return jsonb_build_object('ok',true,'linked',false,'reason','taken');
  end if;
  if g is null then
    update customers set auth_user_id=u, updated_at=now() where id=d and auth_user_id is null;
    return jsonb_build_object('ok',true,'linked',true);
  end if;
  select phone into dphone from customers where id=d;
  update orders set customer_id=g where customer_id=d;
  update customer_addresses set customer_id=g, is_default=false where customer_id=d;
  update customer_devices set customer_id=g where customer_id=d;
  delete from customers where id=d;
  update customers set phone=dphone, updated_at=now() where id=g and phone is null and dphone is not null;
  if not exists(select 1 from customer_addresses where customer_id=g and is_default) then
    update customer_addresses set is_default=true
     where id=(select id from customer_addresses where customer_id=g order by created_at limit 1);
  end if;
  return jsonb_build_object('ok',true,'linked',true,'merged',true);
end $$;

-- 4) customer_remember: فرع لعميل جوجل
create or replace function public.customer_remember(p_order_no text, p_phone text, p_token text default null,
  p_address text default null, p_lat double precision default null, p_lng double precision default null,
  p_label text default null, p_default boolean default false)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare ph text:=norm_phone(p_phone); o orders; c customers; v_tok text; v_auth boolean:=false; v_cid uuid;
begin
  if length(ph) not between 8 and 15 then return jsonb_build_object('ok',false,'error','bad_phone'); end if;
  select * into o from orders
   where order_no=upper(trim(coalesce(p_order_no,''))) and norm_phone(phone)=ph and kind='order'
     and created_at>now()-interval '6 hours' limit 1;
  if not found then return jsonb_build_object('ok',false,'error','order_not_found'); end if;
  v_cid:=cust_by_token(p_token);
  -- عميل داخل بحساب جوجل (من غير توكن جهاز): نربط الطلب بملفه
  if v_cid is not null and auth.uid() is not null and exists(select 1 from customers where id=v_cid and auth_user_id=auth.uid()) then
    update orders set customer_id=v_cid where id=o.id and customer_id is null;
    if p_address is not null then perform cust_add_address(v_cid,p_label,p_address,p_lat,p_lng,p_default); end if;
    return jsonb_build_object('ok',true,'recognized',true,'token',null,'name',(select name from customers where id=v_cid));
  end if;
  select * into c from customers where phone=ph;
  if not found then
    insert into customers(phone,name) values(ph,left(trim(o.customer_name),80)) on conflict (phone) do nothing;
    select * into c from customers where phone=ph;
  end if;
  if v_cid is not null and v_cid=c.id then v_auth:=true;
  elsif not exists(select 1 from customer_devices where customer_id=c.id)
    and not exists(select 1 from orders where customer_id=c.id) then
    v_tok:=cust_new_token(c.id); v_auth:=true;
  end if;
  if not v_auth then return jsonb_build_object('ok',true,'recognized',false,'needs_recovery',true); end if;
  update orders set customer_id=c.id where id=o.id and customer_id is null;
  if p_address is not null then perform cust_add_address(c.id,p_label,p_address,p_lat,p_lng,p_default); end if;
  return jsonb_build_object('ok',true,'recognized',true,'token',v_tok,'name',c.name);
end $$;

revoke all on function public.customer_google_login(), public.customer_google_link(text) from public, anon;
grant execute on function public.customer_google_login(), public.customer_google_link(text) to authenticated;

commit;
