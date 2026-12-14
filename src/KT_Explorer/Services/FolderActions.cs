using System.Diagnostics;
using System.IO;
using System.Runtime.InteropServices;
using IDataObject = System.Runtime.InteropServices.ComTypes.IDataObject;
using System.Windows;
using System.Windows.Interop;

namespace KT_Explorer.Services;

/// <summary>フォルダ・ファイルへの小さな操作(一覧とツリーの右クリックメニューで共用する)。</summary>
public static class FolderActions
{
    /// <summary>
    /// Windows のエクスプローラーで開く。フォルダはその中を開き、ファイルは親フォルダを開いて、そのファイルを選んだ状態にする。
    /// 「Explorer を取り込む」がオンでも、ここで開いた窓は取り込まない。
    /// </summary>
    public static void OpenInExplorer(string path)
    {
        bool folder = Directory.Exists(path);
        if (!folder && !File.Exists(path)) return;
        string? shown = folder ? path : Path.GetDirectoryName(path);
        if (shown == null) return;
        ExplorerCaptureService.Ignore(shown);
        try
        {
            Process.Start(ExplorerStartInfo(path, folder));
        }
        catch (Exception ex)
        {
            MessageBox.Show($"エクスプローラーを開けませんでした。\n{ex.Message}", "KT_Explorer", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }

    // explorer.exe は "," を区切りとして読むので、パスは必ず引用符で囲む
    internal static ProcessStartInfo ExplorerStartInfo(string path, bool folder) =>
        new("explorer.exe", folder ? $"\"{path}\"" : $"/select,\"{path}\"");

    /// <summary>
    /// Windows のプロパティ画面を出す(ファイル・フォルダ・ドライブ)。
    /// Process.Start の "properties" 動詞は、この画面に必要な指定(SEE_MASK_INVOKEIDLIST)を渡さないので、使わない。
    /// </summary>
    public static void ShowProperties(string path)
    {
        var window = Application.Current?.MainWindow;
        var owner = window == null ? IntPtr.Zero : new WindowInteropHelper(window).Handle;
        if (!SHObjectProperties(owner, SHOP_FILEPATH, path, null))
            MessageBox.Show($"プロパティを表示できませんでした。\n{path}", "KT_Explorer", MessageBoxButton.OK, MessageBoxImage.Warning);
    }

    /// <summary>
    /// 選んだ項目のプロパティ。1 つならその項目の画面、2 つ以上なら、サイズや数を合計した 1 つの画面(エクスプローラーと同じ)。
    /// 検索結果のように、別々のフォルダの項目が混ざっていてもよい。
    /// </summary>
    public static void ShowProperties(IReadOnlyList<string> paths)
    {
        if (paths.Count == 1) { ShowProperties(paths[0]); return; }
        if (paths.Count == 0) return;

        var pidls = new List<IntPtr>();
        try
        {
            foreach (var path in paths)
            {
                Marshal.ThrowExceptionForHR(SHParseDisplayName(path, IntPtr.Zero, out var pidl, 0, out _));
                pidls.Add(pidl);
            }
            Marshal.ThrowExceptionForHR(SHCreateShellItemArrayFromIDLists((uint)pidls.Count, pidls.ToArray(), out var items));
            var handler = BHID_DataObject;
            var iid = typeof(IDataObject).GUID;
            Marshal.ThrowExceptionForHR(items.BindToHandler(IntPtr.Zero, ref handler, ref iid, out var data));
            Marshal.ThrowExceptionForHR(SHMultiFileProperties((IDataObject)data, 0));
        }
        catch (Exception ex)
        {
            MessageBox.Show($"プロパティを表示できませんでした。\n{ex.Message}", "KT_Explorer", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
        finally
        {
            foreach (var pidl in pidls) Marshal.FreeCoTaskMem(pidl);
        }
    }

    private static readonly Guid BHID_DataObject = new("B8C0BD9F-ED24-455C-83E6-D5390C4FE8C4");

    [ComImport, Guid("b63ea76d-1f85-456f-a19c-48159efa858b"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    private interface IShellItemArray
    {
        // 使うのは、最初のメソッドだけ
        [PreserveSig] int BindToHandler(IntPtr pbc, ref Guid bhid, ref Guid riid, [MarshalAs(UnmanagedType.IUnknown)] out object ppv);
    }

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    private static extern int SHParseDisplayName(string name, IntPtr bindContext, out IntPtr pidl, uint sfgaoIn, out uint sfgaoOut);

    [DllImport("shell32.dll")]
    private static extern int SHCreateShellItemArrayFromIDLists(uint count, IntPtr[] pidls, out IShellItemArray items);

    [DllImport("shell32.dll")]
    private static extern int SHMultiFileProperties(IDataObject data, uint flags);

    private const uint SHOP_FILEPATH = 0x2;

    [DllImport("shell32.dll", CharSet = CharSet.Unicode)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool SHObjectProperties(IntPtr hwnd, uint shopObjectType, string pszObjectName, string? pszPropertyPage);

    public static void CopyPathText(IEnumerable<string> paths)
    {
        try { Clipboard.SetText(string.Join(Environment.NewLine, paths)); }
        catch { /* クリップボード使用中 */ }
    }

    /// <summary>そのフォルダで、ターミナルを開く。Windows Terminal があればそれを、なければ PowerShell を使う。</summary>
    public static void OpenTerminal(string folder)
    {
        if (!Directory.Exists(folder)) return;
        try
        {
            Process.Start(new ProcessStartInfo("wt.exe") { ArgumentList = { "-d", folder }, UseShellExecute = true });
            return;
        }
        catch { /* Windows Terminal が無い */ }

        try
        {
            Process.Start(new ProcessStartInfo("powershell.exe") { WorkingDirectory = folder, ArgumentList = { "-NoExit" }, UseShellExecute = true });
        }
        catch (Exception ex)
        {
            MessageBox.Show($"ターミナルを開けませんでした。\n{ex.Message}", "KT_Explorer", MessageBoxButton.OK, MessageBoxImage.Warning);
        }
    }

    /// <summary>クリップボードにあるファイルを、指定フォルダへ貼り付ける。貼り付けられるものが無ければ false。</summary>
    public static bool PasteInto(string destDir, IntPtr owner)
    {
        var clip = ClipboardService.GetFiles();
        if (clip == null || !Directory.Exists(destDir)) return false;
        var (paths, cut) = clip.Value;

        if (paths.Any(s => Directory.Exists(s) && FileOperationService.IsInsideOrSame(s, destDir)))
        {
            MessageBox.Show("フォルダを、そのフォルダ自身の中へはコピー・移動できません。", "KT_Explorer",
                MessageBoxButton.OK, MessageBoxImage.Warning);
            return true;
        }
        if (cut) // 切り取り→同じ場所へは何もしない
            paths = paths.Where(p => !string.Equals(Path.GetDirectoryName(p.TrimEnd('\\')), destDir.TrimEnd('\\'),StringComparison.OrdinalIgnoreCase)).ToList();
        if (paths.Count == 0) return true;

        var result = FileOperationService.Transfer(paths, destDir, move: cut, owner);
        if (result == FileOperationService.Result.Failed)
            MessageBox.Show("一部の操作を完了できませんでした。", "KT_Explorer", MessageBoxButton.OK, MessageBoxImage.Warning);
        if (cut && result == FileOperationService.Result.Done) ClipboardService.Clear();
        return true;
    }
}
