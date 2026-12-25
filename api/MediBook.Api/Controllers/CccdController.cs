using System.Text;
using System.Text.Json;
using System.Text.RegularExpressions;
using MediBook.Api.Data;
using Microsoft.AspNetCore.Authorization;
using Microsoft.AspNetCore.Mvc;
using Microsoft.AspNetCore.RateLimiting;

namespace MediBook.Api.Controllers;

public record CccdYeuCau(string? SoCccd);
public record DangNhapCccdYeuCau(string? SoCccd, string? MatKhau);

/// <summary>
/// Đăng nhập bằng CCCD (dành cho bệnh nhân, chưa cần token).
/// Mã QR trên CCCD là mã tĩnh, ai có ảnh cũng quét được, nên CCCD chỉ thay cho việc gõ email:
/// vẫn phải đúng mật khẩu mới vào được. API không bao giờ trả email ra ngoài.
/// </summary>
[ApiController]
[AllowAnonymous]
[EnableRateLimiting("cccd")]
[Route("api/tai-khoan/cccd")]
[Produces("application/json")]
public class CccdController(CoSoDuLieu db, IHttpClientFactory http, ChanDoMatKhau chan) : ControllerBase
{
    /// <summary>Số CCCD này đã có tài khoản bệnh nhân chưa.</summary>
    [HttpPost("kiem-tra")]
    public async Task<IActionResult> KiemTra([FromBody] CccdYeuCau yc) =>
        Ok(new { daCoTaiKhoan = await TimEmailAsync(HopLe(yc.SoCccd)) != null });

    /// <summary>Đăng nhập bằng số CCCD + mật khẩu. Trả về refresh token để ứng dụng mở phiên Supabase.</summary>
    [HttpPost("dang-nhap")]
    public async Task<IActionResult> DangNhap([FromBody] DangNhapCccdYeuCau yc)
    {
        var cccd = HopLe(yc.SoCccd);
        if (string.IsNullOrEmpty(yc.MatKhau)) throw new LoiNghiepVu("Mật khẩu không được để trống");
        if (chan.DangKhoa(cccd)) throw new LoiNghiepVu("Bạn đã nhập sai nhiều lần. Vui lòng thử lại sau 5 phút.");

        var email = await TimEmailAsync(cccd) ?? throw new LoiNghiepVu("CCCD này chưa có tài khoản");

        HttpResponseMessage tl;
        try
        {
            var than = new StringContent(
                JsonSerializer.Serialize(new { email, password = yc.MatKhau }), Encoding.UTF8, "application/json");
            tl = await http.CreateClient("supabase-auth").PostAsync("token?grant_type=password", than);
        }
        catch (Exception e) when (e is HttpRequestException or TaskCanceledException)
        {
            throw new LoiNghiepVu("Máy chủ đăng nhập đang bận. Vui lòng thử lại.");
        }
        using (tl)
        {
            if ((int)tl.StatusCode == 400)
            {
                chan.GhiSai(cccd);
                throw new LoiNghiepVu("Mật khẩu không đúng");
            }
            if (!tl.IsSuccessStatusCode) throw new LoiNghiepVu("Máy chủ đăng nhập đang bận. Vui lòng thử lại.");

            chan.XoaDem(cccd);
            var j = await tl.Content.ReadFromJsonAsync<JsonElement>();
            return Ok(new { refreshToken = j.GetProperty("refresh_token").GetString() });
        }
    }

    private static string HopLe(string? so) =>
        so != null && Regex.IsMatch(so, "^[0-9]{12}$") ? so : throw new LoiNghiepVu("Số CCCD phải gồm đúng 12 chữ số");

    private Task<string?> TimEmailAsync(string cccd) => db.LayBangQuyenMayChuAsync("""
        select u.email::text from ho_so h join auth.users u on u.id = h.id
        where h.so_cccd = @cccd and h.vai_tro = 'benh_nhan'
        """, new { cccd });
}
