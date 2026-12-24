-- BƯỚC 17: Thêm hành lang phụ và cầu thang bộ vào sơ đồ bệnh viện. Chạy lại được nhiều lần.
-- Chạy SAU file 14 (nếu chạy lại file 14 thì phải chạy lại file này).
--
-- Vì sao cần: sơ đồ ở file 14 mỗi tầng chỉ có một hành lang và cả viện chỉ có một thang máy,
-- nên giữa hai khu chỉ có đúng một đường. File này tạo các vòng để app vẽ được hai tuyến:
--   nhanh nhất, và một đường khác vẫn đi được.
--
--   Mỗi tầng:   hành lang chính (x = 50)      hành lang phụ (x = 77)
--                    H_41 ───────────────────── P_41
--                    H_54 ── [Thang máy]        P_54 ── [Cầu thang bộ]
--                    H_67 ───────────────────── P_67
--                         [Nhà vệ sinh]          │
--                    H_92 ───────────────────── P_92

-- 1. Cho phép loại khu 'cau_thang'
do $$
declare r record;
begin
  for r in
    select conname from pg_constraint
    where conrelid = 'public.khu_vuc'::regclass and contype = 'c'
      and pg_get_constraintdef(oid) like '%hanh_lang%'
  loop
    execute format('alter table khu_vuc drop constraint %I', r.conname);
  end loop;
end $$;
alter table khu_vuc add constraint khu_vuc_loai_hop_le
  check (loai in ('cong', 'tiep_don', 'thu_ngan', 'phong_kham', 'cls', 'nha_thuoc',
                  'thang_may', 'cau_thang', 'wc', 'khac', 'hanh_lang'));

-- 2. Thu hẹp thang máy và nhà vệ sinh để có chỗ cho hành lang phụ
update khu_vuc set hw = 18 where loai in ('thang_may', 'wc');

-- 3. Thêm cầu thang bộ và các ngã rẽ (tầng 1 – 4)
insert into khu_vuc (ma, ten, mo_ta, loai, tang, x, y, hx, hy, hw, hh)
select 'CT_' || t, 'Cầu thang bộ', '', 'cau_thang', t, 81, 54, 81, 44, 15, 20
from generate_series(1, 4) t
union all
select 'H' || t || '_' || y, 'Hành lang', '', 'hanh_lang', t, 50, y, null, null, null, null
from generate_series(1, 4) t, unnest(array[41, 67, 92]) y
union all
select 'P' || t || '_' || y, 'Hành lang phụ', '', 'hanh_lang', t, 77, y, null, null, null, null
from generate_series(1, 4) t, unnest(array[41, 54, 67, 92]) y
on conflict (ma) do update set ten = excluded.ten, loai = excluded.loai, tang = excluded.tang,
  x = excluded.x, y = excluded.y, hx = excluded.hx, hy = excluded.hy, hw = excluded.hw, hh = excluded.hh;

-- 4. Nối lại các ngã rẽ trên hành lang chính và hành lang phụ: mỗi ngã rẽ nối với ngã rẽ
--    liền sau nó. Độ dài tính từ toạ độ (1 ô = 0,5 m).
delete from loi_di l using khu_vuc a, khu_vuc b
where a.ma = l.tu and b.ma = l.den and a.loai = 'hanh_lang' and b.loai = 'hanh_lang';

insert into loi_di (tu, den, do_dai)
select ma, ma_sau, (y_sau - y) * 0.5
from (
  select ma, y, lead(ma) over w as ma_sau, lead(y) over w as y_sau
  from khu_vuc where loai = 'hanh_lang'
  window w as (partition by tang, x order by y)
) n
where ma_sau is not null
union all
-- hành lang ngang nối hai bên
select 'H' || t || '_' || y, 'P' || t || '_' || y, 13.5
from generate_series(1, 4) t, unnest(array[41, 67, 92]) y
union all
-- cửa cầu thang bộ
select 'CT_' || t, 'P' || t || '_54', 2 from generate_series(1, 4) t
union all
-- đi bộ một tầng cầu thang quy đổi 14 m (thang máy là 10 m)
select 'CT_' || t, 'CT_' || (t + 1), 14 from generate_series(1, 3) t
on conflict (tu, den) do update set do_dai = excluded.do_dai;

-- Kiểm tra: tầng nào cũng phải có 1 cầu thang; tầng 1 có 13 ngã rẽ, tầng 2 – 4 có 12
select tang, count(*) filter (where loai = 'cau_thang') as cau_thang,
       count(*) filter (where loai = 'hanh_lang') as nga_re, count(*) as tong_diem
from khu_vuc group by tang order by tang;
