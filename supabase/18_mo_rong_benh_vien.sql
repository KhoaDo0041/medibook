-- BƯỚC 18: Mở rộng sơ đồ bệnh viện thành hai toà nhà, tách riêng từng phòng cận lâm sàng và
-- thêm 4 dịch vụ. Chạy SAU file 17, chạy lại được nhiều lần.
-- (Chạy lại file 14 hoặc 17 thì phải chạy lại file này.)
--
--   Toà A (x = 0 – 100): sơ đồ cũ.        Toà B (x = 100 – 200): đối xứng với toà A.
--   Mỗi toà có thang máy, cầu thang bộ, nhà vệ sinh riêng.
--   Nối hai toà: tầng 1 có 2 lối, tầng 2 và 3 có 1 cầu nối, tầng 4 KHÔNG có cầu nối.
-- Toạ độ theo lưới 200 x 140, 1 ô = 0,5 m (mặt bằng 100 m x 70 m).

-- 1. Đổi tên các khu ở toà A
update khu_vuc set ten = 'Khu A · X-quang',       mo_ta = 'Chụp X-quang'     where ma = 'KHU_A';
update khu_vuc set ten = 'Khu B · Lấy máu',       mo_ta = 'Lấy máu xét nghiệm' where ma = 'KHU_B';
update khu_vuc set ten = 'Khu C · Điện tim',      mo_ta = 'Đo điện tim (ECG)' where ma = 'KHU_C';
update khu_vuc set ten = 'Thang máy A'    where ma ~ '^TM_[1-4]$';
update khu_vuc set ten = 'Cầu thang bộ A' where ma ~ '^CT_[1-4]$';

-- 2. Các phòng ở toà B. Cột phải mở cửa ở x = 156, cột trái ở x = 144.
insert into khu_vuc (ma, ten, mo_ta, loai, tang, x, y, hx, hy, hw, hh) values
  ('SIEU_AM',    'Khu A · Siêu âm',        'Siêu âm ổ bụng',              'cls',      1, 144, 23, 104, 8, 40, 30),
  ('CT_SCAN',    'Khu A · Chụp CT',        'Cắt lớp vi tính',             'cls',      1, 156, 26, 156, 8, 40, 36),
  ('CAP_CUU',    'Cấp cứu',                'Trực 24/24',                  'khac',     1, 156, 71, 156, 50, 40, 42),
  ('NUOC_TIEU',  'Khu B · Nước tiểu',      'Nhận mẫu nước tiểu',          'cls',      1, 144, 110, 104, 98, 40, 24),
  ('CANG_TIN',   'Căng tin',               '',                            'khac',     1, 156, 110, 156, 98, 40, 24),
  ('SA_TIM',     'Khu C · Siêu âm tim',    '',                            'cls',      2, 144, 23, 104, 8, 40, 30),
  ('HO_HAP',     'Khu C · Đo hô hấp',      'Đo chức năng hô hấp',         'cls',      2, 156, 26, 156, 8, 40, 36),
  ('PHCN',       'Phục hồi chức năng',     'Vật lý trị liệu',             'khac',     2, 156, 71, 156, 50, 40, 42),
  ('TIEM_CHUNG', 'Tiêm chủng',             '',                            'khac',     2, 144, 110, 104, 98, 40, 24),
  ('CHO_B2',     'Sảnh chờ B, tầng 2',     '',                            'khac',     2, 156, 110, 156, 98, 40, 24),
  ('TIEU_PHAU',  'Phòng tiểu phẫu',        '',                            'khac',     3, 144, 23, 104, 8, 40, 30),
  ('NOI_SOI',    'Khu C · Nội soi',        'Nội soi dạ dày',              'cls',      3, 156, 26, 156, 8, 40, 36),
  ('HOI_TINH',   'Phòng hồi tỉnh',         '',                            'khac',     3, 156, 71, 156, 50, 40, 42),
  ('DINH_DUONG', 'Tư vấn dinh dưỡng',      '',                            'khac',     3, 144, 110, 104, 98, 40, 24),
  ('CHO_B3',     'Sảnh chờ B, tầng 3',     '',                            'khac',     3, 156, 110, 156, 98, 40, 24),
  ('DAO_TAO',    'Phòng đào tạo',          '',                            'khac',     4, 144, 23, 104, 8, 40, 30),
  ('NOI_TRU_1',  'Khoa nội trú 1',         'Phòng 421 – 430',             'khac',     4, 156, 26, 156, 8, 40, 36),
  ('NOI_TRU_2',  'Khoa nội trú 2',         'Phòng 431 – 440',             'khac',     4, 156, 71, 156, 50, 40, 42),
  ('KHO_DUOC',   'Kho dược',               '',                            'khac',     4, 144, 110, 104, 98, 40, 24),
  ('CHO_B4',     'Sảnh chờ B, tầng 4',     '',                            'khac',     4, 156, 110, 156, 98, 40, 24)
on conflict (ma) do update set ten = excluded.ten, mo_ta = excluded.mo_ta, loai = excluded.loai,
  tang = excluded.tang, x = excluded.x, y = excluded.y,
  hx = excluded.hx, hy = excluded.hy, hw = excluded.hw, hh = excluded.hh;

-- 3. Thang máy, cầu thang, nhà vệ sinh và các ngã rẽ của toà B
insert into khu_vuc (ma, ten, mo_ta, loai, tang, x, y, hx, hy, hw, hh)
select 'TM_B' || t, 'Thang máy B', '', 'thang_may', t, 144, 54, 126, 44, 18, 20 from generate_series(1, 4) t
union all
select 'CT_B' || t, 'Cầu thang bộ B', '', 'cau_thang', t, 119, 54, 104, 44, 15, 20 from generate_series(1, 4) t
union all
select 'WC_B' || t, 'Nhà vệ sinh', '', 'wc', t, 144, 78, 126, 70, 18, 16 from generate_series(1, 4) t
union all
select 'K' || t || '_' || y, 'Hành lang', '', 'hanh_lang', t, 150, y, null, null, null, null
from generate_series(1, 4) t, unnest(array[23, 26, 41, 54, 67, 71, 78, 92, 110]) y
union all
select 'Q' || t || '_' || y, 'Hành lang phụ', '', 'hanh_lang', t, 123, y, null, null, null, null
from generate_series(1, 4) t, unnest(array[41, 54, 67, 92]) y
on conflict (ma) do update set ten = excluded.ten, loai = excluded.loai, tang = excluded.tang,
  x = excluded.x, y = excluded.y, hx = excluded.hx, hy = excluded.hy, hw = excluded.hw, hh = excluded.hh;

-- 4. Lối đi (độ dài = khoảng cách trên sơ đồ x 0,5 m)
delete from loi_di l using khu_vuc a, khu_vuc b
where a.ma = l.tu and b.ma = l.den and a.loai = 'hanh_lang' and b.loai = 'hanh_lang';

insert into loi_di (tu, den, do_dai)
-- dọc mỗi hành lang: ngã rẽ nối với ngã rẽ liền sau
select ma, ma_sau, (y_sau - y) * 0.5
from (
  select ma, y, lead(ma) over w as ma_sau, lead(y) over w as y_sau
  from khu_vuc where loai = 'hanh_lang'
  window w as (partition by tang, x order by y)
) n
where ma_sau is not null
union all
-- hành lang ngang trong mỗi toà
select 'H' || t || '_' || y, 'P' || t || '_' || y, 13.5
from generate_series(1, 4) t, unnest(array[41, 67, 92]) y
union all
select 'Q' || t || '_' || y, 'K' || t || '_' || y, 13.5
from generate_series(1, 4) t, unnest(array[41, 67, 92]) y
union all
-- nối hai toà
select 'P' || t || '_41', 'Q' || t || '_41', 23 from generate_series(1, 3) t
union all
select 'P1_92', 'Q1_92', 23
union all
-- cửa các phòng, thang máy, nhà vệ sinh toà B ra hành lang chính
select k.ma, 'K' || k.tang || '_' || k.y::int, 3
from khu_vuc k where k.x in (144, 156)
union all
select 'CT_B' || t, 'Q' || t || '_54', 2 from generate_series(1, 4) t
union all
-- Thang quy đổi ra mét đi bộ theo thời gian: thang máy A 10 m mỗi tầng, thang máy B 16 m (đời cũ,
-- chạy chậm hơn), cầu thang bộ 20 m
select 'TM_B' || t, 'TM_B' || (t + 1), 16 from generate_series(1, 3) t
union all
select c || t, c || (t + 1), 20 from generate_series(1, 3) t, unnest(array['CT_', 'CT_B']) c
on conflict (tu, den) do update set do_dai = excluded.do_dai;

-- 5. Mỗi dịch vụ về đúng phòng của nó, thêm 4 dịch vụ mới (kết quả là KẾT QUẢ MẪU cho demo)
update dich_vu_cls set ma_khu = 'SIEU_AM'   where ma = 'SA_BUNG';
update dich_vu_cls set ma_khu = 'NUOC_TIEU' where ma = 'XN_NUOC_TIEU';

insert into dich_vu_cls (ma, ten, ma_khu, gia, thoi_gian_phut, can_nhin_an, muc_dich, chuan_bi, ket_qua_mau) values
  ('CT_NGUC', 'Chụp CT ngực', 'CT_SCAN', 900000, 20, false,
   'Xem chi tiết phổi và trung thất khi phim X-quang chưa đủ rõ.',
   'Tháo đồ kim loại. Báo trước nếu có thai hoặc từng dị ứng thuốc cản quang.',
   'Nhu mô phổi hai bên chưa ghi nhận tổn thương khu trú. (Kết quả mẫu dùng cho demo)'),
  ('SA_TIM', 'Siêu âm tim', 'SA_TIM', 250000, 20, false,
   'Xem kích thước buồng tim, van tim và khả năng co bóp.',
   'Mặc áo dễ mở phần ngực, nằm nghiêng trái theo hướng dẫn.',
   'Chức năng tâm thu thất trái bảo tồn, các van tim chưa ghi nhận bất thường. (Kết quả mẫu dùng cho demo)'),
  ('HO_HAP', 'Đo chức năng hô hấp', 'HO_HAP', 150000, 20, false,
   'Đo lượng khí hít vào, thở ra để tìm dấu hiệu tắc nghẽn đường thở.',
   'Mặc quần áo rộng. Báo trước các thuốc xịt, thuốc hen đang dùng.',
   'Các chỉ số hô hấp trong giới hạn bình thường. (Kết quả mẫu dùng cho demo)'),
  ('NOI_SOI', 'Nội soi dạ dày', 'NOI_SOI', 600000, 30, true,
   'Quan sát trực tiếp thực quản, dạ dày, tá tràng.',
   'Nhịn ăn ít nhất 6 – 8 tiếng. Báo trước tiền sử dị ứng và thuốc chống đông đang dùng.',
   'Niêm mạc hang vị sung huyết nhẹ, không thấy ổ loét. (Kết quả mẫu dùng cho demo)')
on conflict (ma) do update set ten = excluded.ten, ma_khu = excluded.ma_khu, gia = excluded.gia,
  thoi_gian_phut = excluded.thoi_gian_phut, can_nhin_an = excluded.can_nhin_an, muc_dich = excluded.muc_dich,
  chuan_bi = excluded.chuan_bi, ket_qua_mau = excluded.ket_qua_mau;

-- Kiểm tra: 10 dịch vụ, ở 9 phòng khác nhau
select k.tang, case when k.x < 100 then 'Toà A' else 'Toà B' end as toa, k.ten as phong, d.ten as dich_vu
from dich_vu_cls d join khu_vuc k on k.ma = d.ma_khu
order by k.tang, toa, k.ten, d.ten;
