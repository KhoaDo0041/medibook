using System.Collections.Concurrent;

namespace MediBook.Api.Data;

/// <summary>
/// Nhập sai mật khẩu 5 lần liên tiếp thì khoá đăng nhập bằng CCCD đó trong 5 phút.
/// Lưu trong bộ nhớ nên API khởi động lại là hết khoá.
/// </summary>
public class ChanDoMatKhau
{
    private const int SoLanToiDa = 5;
    private static readonly TimeSpan ThoiGianKhoa = TimeSpan.FromMinutes(5);
    private readonly ConcurrentDictionary<string, (int SoLan, DateTime Luc)> _sai = new();

    public bool DangKhoa(string cccd) =>
        _sai.TryGetValue(cccd, out var s) && s.SoLan >= SoLanToiDa && DateTime.UtcNow - s.Luc < ThoiGianKhoa;

    public void GhiSai(string cccd) => _sai.AddOrUpdate(cccd, (1, DateTime.UtcNow),
        (_, s) => (DateTime.UtcNow - s.Luc >= ThoiGianKhoa ? 1 : s.SoLan + 1, DateTime.UtcNow));

    public void XoaDem(string cccd) => _sai.TryRemove(cccd, out _);
}
