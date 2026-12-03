using MediBook.Api.Data;
using Microsoft.AspNetCore.Mvc;

namespace MediBook.Api.Controllers;

public record GiayToYeuCau(
    string? SoCccd, string? HoTen, DateOnly? NgaySinh, string? GioiTinh, string? DiaChi,
    string? MaBhyt, DateOnly? HanBhyt, int? MucHuong, string? NoiDkKcb);

/// <summary>
/// Giấy tờ (CCCD, thẻ BHYT), viện phí (trừ BHYT) và lịch sử xét nghiệm.
/// </summary>
[Route("api")]
public class VienPhiController(CoSoDuLieu db) : CoSoController(db)
{
    /// <summary>CCCD và thẻ BHYT của người đang đăng nhập.</summary>
    [HttpGet("tai-khoan/giay-to")]
    public Task<IActionResult> GiayTo() => JsonTuSql("""
        select json_build_object(
                 'ho_ten', ho_ten, 'ngay_sinh', ngay_sinh, 'gioi_tinh', gioi_tinh, 'dia_chi', dia_chi,
                 'so_cccd', so_cccd, 'ma_bhyt', ma_bhyt, 'han_bhyt', han_bhyt,
                 'muc_huong_bhyt', muc_huong_bhyt, 'noi_dk_kcb', noi_dk_kcb)
        from ho_so where id = auth.uid()
        """);

    /// <summary>Cập nhật CCCD (có thể kèm thông tin đọc từ QR) và thẻ BHYT. Mã thẻ 15 ký tự tự suy ra mức hưởng.</summary>
    [HttpPost("tai-khoan/giay-to")]
    public async Task<IActionResult> CapNhatGiayTo([FromBody] GiayToYeuCau yc)
    {
        await Db.ThucThiAsync(User,
            "select cap_nhat_giay_to(@cccd::text, @ten::text, @ns::date, @gt::text, @dc::text, @bhyt::text, @han::date, @mh::int, @noi::text)",
            new
            {
                cccd = yc.SoCccd, ten = yc.HoTen, ns = yc.NgaySinh, gt = yc.GioiTinh, dc = yc.DiaChi,
                bhyt = yc.MaBhyt, han = yc.HanBhyt, mh = yc.MucHuong, noi = yc.NoiDkKcb,
            });
        return NoContent();
    }

    /// <summary>Hoá đơn của lượt khám: loai = cls (cận lâm sàng) hoặc vien_phi (tiền khám + thuốc). Đã trừ BHYT.</summary>
    [HttpGet("luot-kham/{id:int}/hoa-don")]
    public Task<IActionResult> HoaDon(int id, [FromQuery] string loai = "vien_phi") => JsonTuSql(
        "select xem_hoa_don(@id, @loai)", new { id, loai });

    /// <summary>Thanh toán viện phí sau khám (mô phỏng). Trả về số tiền bệnh nhân trả.</summary>
    [HttpPost("luot-kham/{id:int}/thanh-toan-vien-phi")]
    public Task<IActionResult> ThanhToanVienPhi(int id) => JsonTuSql(
        "select json_build_object('so_tien', thanh_toan_vien_phi(@id))", new { id });

    /// <summary>Lịch sử xét nghiệm / cận lâm sàng. Không truyền benhNhanId = của chính mình;
    /// bác sĩ truyền id bệnh nhân đã từng khám với mình.</summary>
    [HttpGet("lich-su-cls")]
    public Task<IActionResult> LichSuCls([FromQuery] Guid? benhNhanId) => JsonTuSql(
        "select lich_su_cls(@bn::uuid)", new { bn = benhNhanId });
}
