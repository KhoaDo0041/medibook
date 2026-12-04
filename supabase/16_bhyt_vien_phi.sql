-- BƯỚC 16: CCCD + thẻ BHYT trong hồ sơ, viện phí (tiền khám + cận lâm sàng + thuốc, trừ BHYT),
-- lịch sử xét nghiệm cho bệnh nhân và bác sĩ. Chạy lại được nhiều lần. Chạy SAU file 14.
--
-- Lưu ý: thanh toán là MÔ PHỎNG cho đồ án (không nối cổng thanh toán). Mức hưởng BHYT áp dụng
-- đơn giản cho mọi khoản (khám, cận lâm sàng, thuốc), chưa xét đúng tuyến / trần thanh toán.

-- ===== 1. CCCD và BHYT trong hồ sơ =====
alter table ho_so add column if not exists so_cccd        text;
alter table ho_so add column if not exists ma_bhyt        text;
alter table ho_so add column if not exists han_bhyt       date;
alter table ho_so add column if not exists muc_huong_bhyt smallint;
alter table ho_so add column if not exists noi_dk_kcb     text;   -- nơi đăng ký khám chữa bệnh ban đầu

-- Giới tính: bảng cũ có ràng buộc ho_so_gioi_tinh_check với giá trị khác với QR CCCD ("Nam" / "Nữ").
-- Bỏ ràng buộc cũ, chuẩn hoá dữ liệu cũ rồi đặt lại ràng buộc theo cách ghi trên CCCD.
alter table ho_so drop constraint if exists ho_so_gioi_tinh_check;
update ho_so set gioi_tinh = case lower(trim(gioi_tinh))
    when 'nam' then 'Nam' when 'male' then 'Nam' when 'm' then 'Nam'
    when 'nữ' then 'Nữ' when 'nu' then 'Nữ' when 'female' then 'Nữ' when 'f' then 'Nữ'
    when 'khác' then 'Khác' when 'khac' then 'Khác' when 'other' then 'Khác'
    else null end
  where gioi_tinh is not null and gioi_tinh not in ('Nam', 'Nữ', 'Khác');
alter table ho_so add constraint ho_so_gioi_tinh_check
  check (gioi_tinh is null or gioi_tinh in ('Nam', 'Nữ', 'Khác'));

alter table ho_so drop constraint if exists ho_so_cccd_hop_le;
alter table ho_so add constraint ho_so_cccd_hop_le check (so_cccd is null or so_cccd ~ '^[0-9]{12}$');
alter table ho_so drop constraint if exists ho_so_bhyt_hop_le;
-- Mã thẻ cũ 15 ký tự (VD: DN4797915123456) hoặc mã số BHXH 10 số
alter table ho_so add constraint ho_so_bhyt_hop_le
  check (ma_bhyt is null or ma_bhyt ~ '^[A-Z]{2}[1-5][0-9]{12}$' or ma_bhyt ~ '^[0-9]{10}$');
alter table ho_so drop constraint if exists ho_so_muc_huong_hop_le;
alter table ho_so add constraint ho_so_muc_huong_hop_le
  check (muc_huong_bhyt is null or muc_huong_bhyt in (80, 95, 100));
create unique index if not exists ho_so_cccd_duy_nhat on ho_so (so_cccd) where so_cccd is not null;

-- Bệnh nhân tự cập nhật giấy tờ (thông tin đọc từ QR CCCD được ghi đè lên họ tên, ngày sinh…).
-- Tham số null = giữ nguyên giá trị cũ. Mã thẻ 15 ký tự tự suy ra mức hưởng nếu không truyền.
drop function if exists public.cap_nhat_giay_to(text, text, date, text, text, text, date, int, text);
create or replace function public.cap_nhat_giay_to(
  p_so_cccd    text,
  p_ho_ten     text,
  p_ngay_sinh  date,
  p_gioi_tinh  text,
  p_dia_chi    text,
  p_ma_bhyt    text,
  p_han_bhyt   date,
  p_muc_huong  int,
  p_noi_dk_kcb text
)
returns void
language plpgsql security definer set search_path = public as $$
declare
  v_cccd text := nullif(regexp_replace(coalesce(p_so_cccd, ''), '\s', '', 'g'), '');
  v_bhyt text := nullif(upper(regexp_replace(coalesce(p_ma_bhyt, ''), '\s', '', 'g')), '');
  v_mh   int  := p_muc_huong;
begin
  if auth.uid() is null then raise exception 'Vui lòng đăng nhập'; end if;
  if v_cccd is not null and v_cccd !~ '^[0-9]{12}$' then
    raise exception 'Số CCCD phải gồm đúng 12 chữ số';
  end if;
  if v_cccd is not null and exists (select 1 from ho_so where so_cccd = v_cccd and id <> auth.uid()) then
    raise exception 'Số CCCD này đã được dùng cho tài khoản khác';
  end if;
  if v_bhyt is not null and v_bhyt !~ '^[A-Z]{2}[1-5][0-9]{12}$' and v_bhyt !~ '^[0-9]{10}$' then
    raise exception 'Mã thẻ BHYT gồm 15 ký tự (VD: DN4797915123456) hoặc mã số BHXH 10 số';
  end if;
  if v_bhyt is not null and v_mh is null and length(v_bhyt) = 15 then
    -- Ký tự thứ 3 của mã thẻ là mức hưởng: 1, 2, 5 → 100%; 3 → 95%; 4 → 80%
    v_mh := case substr(v_bhyt, 3, 1) when '3' then 95 when '4' then 80 else 100 end;
  end if;
  if v_bhyt is not null and v_mh is null then
    raise exception 'Vui lòng chọn mức hưởng BHYT (80%%, 95%% hoặc 100%%)';
  end if;
  if v_mh is not null and v_mh not in (80, 95, 100) then
    raise exception 'Mức hưởng BHYT chỉ là 80%%, 95%% hoặc 100%%';
  end if;
  if p_ngay_sinh is not null and (p_ngay_sinh > current_date or p_ngay_sinh < date '1900-01-01') then
    raise exception 'Ngày sinh không hợp lệ';
  end if;

  update ho_so set
    so_cccd        = v_cccd,
    ho_ten         = coalesce(nullif(trim(p_ho_ten), ''), ho_ten),
    ngay_sinh      = coalesce(p_ngay_sinh, ngay_sinh),
    gioi_tinh      = coalesce(nullif(trim(p_gioi_tinh), ''), gioi_tinh),
    dia_chi        = coalesce(nullif(trim(p_dia_chi), ''), dia_chi),
    ma_bhyt        = v_bhyt,
    han_bhyt       = case when v_bhyt is null then null else p_han_bhyt end,
    muc_huong_bhyt = case when v_bhyt is null then null else v_mh end,
    noi_dk_kcb     = case when v_bhyt is null then null else nullif(trim(p_noi_dk_kcb), '') end
  where id = auth.uid();
end $$;

-- Mức hưởng BHYT còn hiệu lực vào ngày khám (0 nếu không có thẻ hoặc thẻ hết hạn)
create or replace function public._muc_huong_bhyt(p_benh_nhan uuid, p_ngay date)
returns int
language sql stable security definer set search_path = public as $$
  select coalesce((
    select case when h.ma_bhyt is not null and (h.han_bhyt is null or h.han_bhyt >= p_ngay)
                then coalesce(h.muc_huong_bhyt, 0) else 0 end
    from ho_so h where h.id = p_benh_nhan), 0);
$$;

-- ===== 2. Giá: tiền khám theo khoa (cột gia_kham đã có), đơn giá thuốc mẫu =====
alter table khoa_benh_vien add column if not exists gia_kham numeric(12,0) default 150000;
update khoa_benh_vien set gia_kham = 150000 where gia_kham is null;

alter table danh_muc_thuoc add column if not exists don_gia int not null default 0;
update danh_muc_thuoc set don_gia = case ten
  when 'Thuốc A' then 2000   -- đồng / viên
  when 'Thuốc B' then 3500
  when 'Thuốc C' then 5000
  when 'Thuốc D' then 4000   -- đồng / gói
  when 'Thuốc E' then 1500   -- đồng / ml
  else don_gia end;

-- ===== 3. Hoá đơn (lưu khi đã thanh toán) =====
create table if not exists hoa_don (
  id             bigserial primary key,
  luot_kham_id   int  not null references luot_kham(id) on delete cascade,
  loai           text not null check (loai in ('cls', 'vien_phi')),
  chi_tiet       jsonb not null default '[]',
  tong_tien      int  not null,
  muc_huong      int  not null default 0,
  bhyt_chi_tra   int  not null default 0,
  benh_nhan_tra  int  not null,
  thoi_diem      timestamptz not null default now(),
  unique (luot_kham_id, loai)
);
alter table hoa_don enable row level security;
drop policy if exists doc_hoa_don on hoa_don;
create policy doc_hoa_don on hoa_don for select to authenticated using (
  exists (
    select 1 from luot_kham lk join ca_kham c on c.id = lk.ca_kham_id
    where lk.id = hoa_don.luot_kham_id
      and (lk.benh_nhan_id = auth.uid() or c.bac_si_id = auth.uid())
  )
);
revoke insert, update, delete on hoa_don from anon, authenticated;

-- Tính hoá đơn (chưa lưu). Không kiểm tra quyền: chỉ gọi từ các hàm bên dưới.
--   cls      : các dịch vụ cận lâm sàng đã chỉ định
--   vien_phi : tiền khám + tiền thuốc theo đơn (số lượng = liều × số lần × số ngày, làm tròn lên)
create or replace function public._tinh_hoa_don(p_luot_kham_id int, p_loai text)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_luot luot_kham;
  v_ca   ca_kham;
  v_ct   jsonb;
  v_tong int;
  v_mh   int;
  v_bhyt int;
begin
  select * into v_luot from luot_kham where id = p_luot_kham_id;
  select * into v_ca from ca_kham where id = v_luot.ca_kham_id;

  if p_loai = 'cls' then
    select coalesce(jsonb_agg(jsonb_build_object(
             'ten', d.ten, 'so_luong', 1, 'don_vi', 'lần', 'don_gia', d.gia, 'thanh_tien', d.gia)
           order by cd.thu_tu), '[]')
    into v_ct
    from chi_dinh_cls cd join dich_vu_cls d on d.id = cd.dich_vu_id
    where cd.luot_kham_id = p_luot_kham_id;
  elsif p_loai = 'vien_phi' then
    select jsonb_build_array(jsonb_build_object(
             'ten', 'Tiền khám bệnh', 'so_luong', 1, 'don_vi', 'lần',
             'don_gia', coalesce(k.gia_kham, 150000)::int, 'thanh_tien', coalesce(k.gia_kham, 150000)::int))
    into v_ct
    from ca_kham c left join khoa_benh_vien k on k.id = c.khoa_benh_vien_id
    where c.id = v_luot.ca_kham_id;
    v_ct := coalesce(v_ct, jsonb_build_array(jsonb_build_object(
              'ten', 'Tiền khám bệnh', 'so_luong', 1, 'don_vi', 'lần', 'don_gia', 150000, 'thanh_tien', 150000)))
            || coalesce((
              select jsonb_agg(jsonb_build_object(
                       'ten', t.ten, 'so_luong', x.sl, 'don_vi', t.don_vi,
                       'don_gia', t.don_gia, 'thanh_tien', x.sl * t.don_gia) order by d.id)
              from don_thuoc_chi_tiet d
              join danh_muc_thuoc t on t.id = d.thuoc_id
              cross join lateral (select ceil(d.lieu_moi_lan * d.so_lan_ngay * d.so_ngay)::int as sl) x
              where d.luot_kham_id = p_luot_kham_id), '[]');
  else
    raise exception 'Loại hoá đơn không hợp lệ';
  end if;

  select coalesce(sum((e->>'thanh_tien')::int), 0) into v_tong from jsonb_array_elements(v_ct) e;
  v_mh := _muc_huong_bhyt(v_luot.benh_nhan_id, v_ca.ngay_kham);
  v_bhyt := round(v_tong * v_mh / 100.0);

  return jsonb_build_object(
    'loai', p_loai, 'chi_tiet', v_ct, 'tong_tien', v_tong, 'muc_huong', v_mh,
    'bhyt_chi_tra', v_bhyt, 'benh_nhan_tra', v_tong - v_bhyt, 'da_thanh_toan', false);
end $$;

-- Xem hoá đơn: đã thanh toán thì trả bản đã lưu, chưa thì trả bản tạm tính.
create or replace function public.xem_hoa_don(p_luot_kham_id int, p_loai text)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_hd hoa_don;
begin
  if not exists (
    select 1 from luot_kham lk join ca_kham c on c.id = lk.ca_kham_id
    where lk.id = p_luot_kham_id and (lk.benh_nhan_id = auth.uid() or c.bac_si_id = auth.uid())
  ) then
    raise exception 'Không tìm thấy lượt khám của bạn';
  end if;

  select * into v_hd from hoa_don where luot_kham_id = p_luot_kham_id and loai = p_loai;
  if found then
    return jsonb_build_object(
      'loai', v_hd.loai, 'chi_tiet', v_hd.chi_tiet, 'tong_tien', v_hd.tong_tien,
      'muc_huong', v_hd.muc_huong, 'bhyt_chi_tra', v_hd.bhyt_chi_tra,
      'benh_nhan_tra', v_hd.benh_nhan_tra, 'da_thanh_toan', true, 'thoi_diem', v_hd.thoi_diem);
  end if;
  return _tinh_hoa_don(p_luot_kham_id, p_loai);
end $$;

-- Lưu hoá đơn đã thanh toán, trả về số tiền bệnh nhân trả
create or replace function public._luu_hoa_don(p_luot_kham_id int, p_loai text)
returns int
language plpgsql security definer set search_path = public as $$
declare
  v jsonb := _tinh_hoa_don(p_luot_kham_id, p_loai);
begin
  insert into hoa_don (luot_kham_id, loai, chi_tiet, tong_tien, muc_huong, bhyt_chi_tra, benh_nhan_tra)
  values (p_luot_kham_id, p_loai, v->'chi_tiet', (v->>'tong_tien')::int, (v->>'muc_huong')::int,
          (v->>'bhyt_chi_tra')::int, (v->>'benh_nhan_tra')::int);
  return (v->>'benh_nhan_tra')::int;
end $$;

-- ===== 4. Thanh toán cận lâm sàng: nay trừ BHYT và lưu hoá đơn =====
create or replace function public.thanh_toan_cls(p_luot_kham_id int)
returns int
language plpgsql security definer set search_path = public as $$
declare
  v_luot luot_kham;
  v_tra  int;
begin
  select * into v_luot from luot_kham where id = p_luot_kham_id and benh_nhan_id = auth.uid() for update;
  if not found then raise exception 'Không tìm thấy lượt khám của bạn'; end if;
  if v_luot.trang_thai <> 'lam_cls' then raise exception 'Lượt khám này không có chỉ định cần thanh toán'; end if;
  if v_luot.da_thanh_toan_cls then raise exception 'Bạn đã thanh toán rồi'; end if;

  delete from hoa_don where luot_kham_id = p_luot_kham_id and loai = 'cls';
  v_tra := _luu_hoa_don(p_luot_kham_id, 'cls');
  update luot_kham set da_thanh_toan_cls = true, ngay_cap_nhat = now() where id = p_luot_kham_id;
  return v_tra;
end $$;

-- ===== 5. Thanh toán viện phí sau khám (tiền khám + thuốc) =====
create or replace function public.thanh_toan_vien_phi(p_luot_kham_id int)
returns int
language plpgsql security definer set search_path = public as $$
declare
  v_luot luot_kham;
begin
  select * into v_luot from luot_kham where id = p_luot_kham_id and benh_nhan_id = auth.uid() for update;
  if not found then raise exception 'Không tìm thấy lượt khám của bạn'; end if;
  if v_luot.trang_thai <> 'da_kham' then raise exception 'Chỉ thanh toán viện phí sau khi khám xong'; end if;
  if exists (select 1 from hoa_don where luot_kham_id = p_luot_kham_id and loai = 'vien_phi') then
    raise exception 'Bạn đã thanh toán viện phí cho lượt khám này';
  end if;
  return _luu_hoa_don(p_luot_kham_id, 'vien_phi');
end $$;

-- ===== 6. Lịch sử xét nghiệm / cận lâm sàng =====
-- Bệnh nhân xem của mình (p_benh_nhan = null). Bác sĩ xem được của bệnh nhân từng khám với mình
-- (toàn bộ lịch sử, kể cả do bác sĩ khác chỉ định, để theo dõi điều trị).
create or replace function public.lich_su_cls(p_benh_nhan uuid default null)
returns jsonb
language plpgsql stable security definer set search_path = public as $$
declare
  v_bn uuid := coalesce(p_benh_nhan, auth.uid());
begin
  if auth.uid() is null then raise exception 'Vui lòng đăng nhập'; end if;
  if v_bn <> auth.uid() and not exists (
    select 1 from luot_kham lk join ca_kham c on c.id = lk.ca_kham_id
    where lk.benh_nhan_id = v_bn and c.bac_si_id = auth.uid()
  ) then
    raise exception 'Bạn chỉ xem được lịch sử của bệnh nhân đã khám với mình';
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'chi_dinh_id', cd.id, 'luot_kham_id', lk.id, 'ten', d.ten, 'ten_khu', k.ten,
             'ket_qua', cd.ket_qua, 'thoi_diem_xong', cd.thoi_diem_xong, 'ngay_kham', c.ngay_kham,
             'ten_bac_si', hs.ho_ten, 'ten_benh_vien', bv.ten_benh_vien, 'ten_khoa', ck.ten_khoa,
             'chan_doan', lk.chan_doan)
           order by cd.thoi_diem_xong desc nulls last, cd.thu_tu)
    from chi_dinh_cls cd
    join luot_kham lk on lk.id = cd.luot_kham_id
    join ca_kham c on c.id = lk.ca_kham_id
    join dich_vu_cls d on d.id = cd.dich_vu_id
    join khu_vuc k on k.ma = d.ma_khu
    left join ho_so hs on hs.id = c.bac_si_id
    left join bac_si bs on bs.id = c.bac_si_id
    left join benh_vien bv on bv.id = bs.benh_vien_id
    left join chuyen_khoa ck on ck.id = bs.chuyen_khoa_id
    where lk.benh_nhan_id = v_bn and cd.trang_thai = 'xong'
  ), '[]');
end $$;

-- ===== 7. Quyền =====
revoke all on function public.cap_nhat_giay_to(text, text, date, text, text, text, date, int, text) from public, anon;
revoke all on function public._muc_huong_bhyt(uuid, date)  from public, anon, authenticated;
revoke all on function public._tinh_hoa_don(int, text)     from public, anon, authenticated;
revoke all on function public._luu_hoa_don(int, text)      from public, anon, authenticated;
revoke all on function public.xem_hoa_don(int, text)       from public, anon;
revoke all on function public.thanh_toan_cls(int)          from public, anon;
revoke all on function public.thanh_toan_vien_phi(int)     from public, anon;
revoke all on function public.lich_su_cls(uuid)            from public, anon;
grant execute on function public.cap_nhat_giay_to(text, text, date, text, text, text, date, int, text) to authenticated;
grant execute on function public.xem_hoa_don(int, text)    to authenticated;
grant execute on function public.thanh_toan_cls(int)       to authenticated;
grant execute on function public.thanh_toan_vien_phi(int)  to authenticated;
grant execute on function public.lich_su_cls(uuid)         to authenticated;
