# タブから Windows 標準のメニュー(SVN などの拡張が出るメニュー)を開く画面テスト: 右クリック →「その他のオプション」、
# Shift+右クリック、標準メニューの「名前の変更」が KT_Explorer の入力画面になること、ペインタブはフォルダを選ぶこと。
# 標準メニューの中の、拡張(SVN など)の項目は押さない。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\ui_tab_shell_menu.ps1'
# 操作するのは %TEMP%\kt_test_ui_tab_shell の中だけ。KT_Explorer が起動中なら、閉じてからテストする(ユーザーの指示)。マウスは実際に動かす。
. (Join-Path $PSScriptRoot 'common.ps1')

$d = New-TestDir 'kt_test_ui_tab_shell'
New-Item -ItemType Directory (Join-Path $d 'work') | Out-Null

function Get-Tabs { @(Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*TabViewModel*' } | Sort-Object { $_.Current.BoundingRectangle.X }) }
function Selected-Tab { Get-Tabs | Where-Object { $_.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected } | Select-Object -First 1 }
function Right-Click($el) {
    $r = $el.Current.BoundingRectangle
    Assert-AppForeground
    [void][KtWin]::SetCursorPos([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2)); Start-Sleep -Milliseconds 500
    [KtWin]::mouse_event(8, 0, 0, 0, [UIntPtr]::Zero); [KtWin]::mouse_event(16, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 600
}
# Windows 標準のメニュー(クラス #32768)は、中の項目が UI Automation に出ないので、Win32 の関数で読む
Add-Type @"
using System; using System.Collections.Generic; using System.Runtime.InteropServices; using System.Text;
public static class KtMenu {
  [StructLayout(LayoutKind.Sequential)] public struct RECT { public int L, T, R, B; }
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern IntPtr FindWindowEx(IntPtr p, IntPtr after, string cls, string title);
  [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
  [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
  [DllImport("user32.dll")] static extern IntPtr SendMessage(IntPtr h, uint msg, IntPtr w, IntPtr l);
  [DllImport("user32.dll")] static extern int GetMenuItemCount(IntPtr menu);
  [DllImport("user32.dll", CharSet=CharSet.Unicode)] static extern int GetMenuString(IntPtr menu, uint item, StringBuilder s, int max, uint flags);
  [DllImport("user32.dll")] static extern bool GetMenuItemRect(IntPtr hwnd, IntPtr menu, uint item, out RECT r);
  public class Item { public string Text; public int X, Y; }
  // そのプロセスの、見えている標準メニューの項目
  public static List<Item> Items(uint process) {
    var list = new List<Item>();
    IntPtr h = IntPtr.Zero;
    while ((h = FindWindowEx(IntPtr.Zero, h, "#32768", null)) != IntPtr.Zero) {
      uint pid; GetWindowThreadProcessId(h, out pid);
      if (pid != process || !IsWindowVisible(h)) continue;
      IntPtr menu = SendMessage(h, 0x01E1, IntPtr.Zero, IntPtr.Zero); // MN_GETHMENU
      for (int i = 0; i < GetMenuItemCount(menu); i++) {
        var sb = new StringBuilder(256);
        GetMenuString(menu, (uint)i, sb, 256, 0x400); // MF_BYPOSITION
        RECT r; if (!GetMenuItemRect(IntPtr.Zero, menu, (uint)i, out r)) continue;
        list.Add(new Item { Text = sb.ToString().Replace("&", ""), X = (r.L + r.R) / 2, Y = (r.T + r.B) / 2 });
      }
    }
    return list;
  }
}
"@
function Native-Item([string]$like) { [KtMenu]::Items([uint32]$global:Kt.Proc.Id) | Where-Object { $_.Text -like $like } | Select-Object -First 1 }

try {
    Start-KtApp
    Move-To "$d\work"

    # ── 1) タブの右クリック →「その他のオプション」で、標準のメニューが出る
    Right-Click (Selected-Tab)
    [void](Wait-Until { [bool](Find-AppMenuItem 'その他のオプション(X)') } 4000 150)
    $more = Find-AppMenuItem 'その他のオプション(X)'
    Check '1) the tab menu has "その他のオプション(X)"' ([bool]$more)
    if (-not $more) { Stop-Test 'no item' }
    $more.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    $shown = Wait-Until { [bool](Native-Item 'プロパティ*') } 8000 200
    Check '1) choosing it opens the Windows menu for the folder' $shown
    Send-Keys '{ESC}' 800

    # ── 2) Shift+右クリックは、タブのメニューを出さず、標準のメニューを直接出す
    [KtWin]::keybd_event(0x10, 0, 0, [UIntPtr]::Zero)
    try { Right-Click (Selected-Tab) } finally { [KtWin]::keybd_event(0x10, 0, 2, [UIntPtr]::Zero) }
    $shown = Wait-Until { [bool](Native-Item 'プロパティ*') } 8000 200
    Check '2) Shift+right click opens the Windows menu directly (no tab menu)' ($shown -and -not (Find-AppMenuItem 'タブを閉じる'))

    # ── 3) 標準のメニューの「名前の変更」は、KT_Explorer の入力画面になり、開いているタブが追従する
    $rename = Native-Item '名前の変更*'
    if (-not $rename) { Stop-Test 'the rename item was not found in the Windows menu' }
    Click-Point $rename.X $rename.Y
    $dialog = Wait-Until { [bool](Find-AppMenuItem '名前の変更') } 5000 150
    Check '3) rename opens the KT_Explorer dialog' $dialog
    if ($dialog) {
        Send-Keys '^a' 200
        Send-Text 'renamed'; Send-Keys '{ENTER}' 1500
        Check '3) the folder is renamed on disk' ((Test-Path -LiteralPath "$d\renamed") -and -not (Test-Path -LiteralPath "$d\work"))
        Check '3) the tab follows the new name' ((Get-PathText) -eq "$d\renamed")
    }

    # ── 4) ペインタブ: 「その他のオプション」の下で、フォルダを選ぶ
    (Find-ById 'Panes2Button').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1500
    Right-Click (Selected-Tab)
    [void](Wait-Until { [bool](Find-AppMenuItem 'その他のオプション(X)') } 4000 150)
    $more = Find-AppMenuItem 'その他のオプション(X)'
    if (-not $more) { Stop-Test 'no item on the pane tab' }
    $more.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 800
    $A = $global:Kt.A
    $children = @($more.FindAll('Descendants', (New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::MenuItem))))
    Check "4) a pane tab lists one entry per pane ($($children.Count))" ($children.Count -eq 2)
    if ($children.Count -eq 2) {
        $children[1].GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
        Check '4) choosing a pane opens the Windows menu' (Wait-Until { [bool](Native-Item 'プロパティ*') } 8000 200)
        Send-Keys '{ESC}' 800
    }
}
catch {
    Write-Output "error: $($_.Exception.Message)`n$($_.ScriptStackTrace)"
    # 原因を調べるための状態: このアプリのウィンドウと、探した側のウィンドウの中の入力欄
    foreach ($w in $global:Kt.Root.FindAll('Children', $global:Kt.PidCond)) {
        $c = $w.Current
        Write-Output "window: name='$($c.Name)' class='$($c.ClassName)' rect=$($c.BoundingRectangle) elements=$($w.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition).Count)"
    }
    Write-Output "searched: name='$($global:Kt.Win.Current.Name)' edits=$((Find-All 'Edit' | ForEach-Object { $_.Current.AutomationId }) -join ',') foreground-is-app=$([KtWin]::ForegroundPid() -eq $global:Kt.Proc.Id)"
    throw
}
finally {
    Stop-KtApp
    Remove-TestDir $d
}
Show-Result
