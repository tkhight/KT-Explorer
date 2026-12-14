# 「エクスプローラーで開く」の画面テスト: メニューの項目、フォルダ・ファイル・タブから開くこと、
# 「開いた Explorer を取り込む」がオンでも、ここで開いた窓は閉じられないこと。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\ui_open_explorer.ps1'
# 操作するのは %TEMP%\kt_test_ui_open_explorer の中だけ。KT_Explorer が起動中なら、閉じてからテストする(ユーザーの指示)。
# 閉じるエクスプローラーの窓は、このテストのフォルダを表示しているものだけ。マウスは実際に動かす(テスト中は触らない)。
. (Join-Path $PSScriptRoot 'common.ps1')

$d = New-TestDir 'kt_test_ui_open_explorer'
New-Item -ItemType Directory "$d\sub" | Out-Null
Set-Content -LiteralPath "$d\a.txt" -Value 'x'

$shell = New-Object -ComObject Shell.Application
# folder を表示しているエクスプローラーの窓
function Explorer-Windows([string]$folder) {
    @($shell.Windows() | Where-Object {
        try { $_.LocationURL -and ([Uri]$_.LocationURL).LocalPath.TrimEnd('\') -eq $folder } catch { $false }
    })
}
function Close-Explorer([string]$folder) {
    foreach ($w in Explorer-Windows $folder) {
        # 同じ窓に別のタブがあるときは、利用者のタブも閉じてしまうので、閉じない
        $same = @($shell.Windows() | Where-Object { $_.HWND -eq $w.HWND })
        if ($same.Count -eq 1) { $w.Quit() } else { Write-Output "   (left open: the Explorer window has other tabs: $folder)" }
    }
    [void](Wait-Until { (Explorer-Windows $folder).Count -eq 0 } 5000 200)
}
# 窓が現れて、取り込みが働く時間(約 3 秒)が過ぎても残っていること
function Stays-Open([string]$folder) {
    if (-not (Wait-Until { (Explorer-Windows $folder).Count -gt 0 } 10000 200)) { return $false }
    Start-Sleep -Seconds 4
    return (Explorer-Windows $folder).Count -gt 0
}
function Right-ClickAt([int]$x, [int]$y) {
    Assert-AppForeground
    [void][KtWin]::SetCursorPos($x, $y); Start-Sleep -Milliseconds 400
    [KtWin]::mouse_event(8, 0, 0, 0, [UIntPtr]::Zero); [KtWin]::mouse_event(16, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 900
}
function Center($el) { $r = $el.Current.BoundingRectangle; @([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2)) }
function List-Row([string]$name) {
    $A = $global:Kt.A
    $byName = New-Object Windows.Automation.PropertyCondition($A::NameProperty, $name)
    Find-All 'DataItem' | Where-Object { $_.FindFirst('Descendants', $byName) } | Select-Object -First 1
}
function Open-RowMenu([string]$name) {
    $row = List-Row $name
    if (-not $row) { Stop-Test "row '$name' not found" }
    $r = $row.Current.BoundingRectangle
    Right-ClickAt ([int]$r.X + 40) ([int]($r.Y + $r.Height / 2))
}
function Press-OpenItem {
    $m = Find-AppMenuItem 'エクスプローラーで開く(L)'
    if (-not $m) { Stop-Test 'the menu item was not found' }
    $m.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
}

try {
    Start-KtApp
    Move-To $d

    # 「開いた Explorer を取り込む」をオンにする(変更はアプリの中だけ: 終了時の保存は走らない)
    (Find-AppMenuItem 'ツール(T)').GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 900
    $capture = Find-AppMenuItem '開いた Explorer を取り込む'
    if (-not $capture) { Stop-Test 'capture setting not found' }
    $toggle = $capture.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern)
    if ($toggle.Current.ToggleState -ne 'On') { $capture.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke() }
    else { Send-Keys '{ESC}' 300 }
    Start-Sleep -Milliseconds 900
    $tabs = @(Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*TabViewModel*' }).Count

    # ── 1) 一覧でフォルダを右クリック → そのフォルダが開き、取り込まれない
    Open-RowMenu 'sub'
    Press-OpenItem
    Check '1) a folder row opens that folder, and the window is not captured' (Stays-Open "$d\sub")
    Close-Explorer "$d\sub"
    Set-Foreground

    # ── 2) ファイルを右クリック → 親フォルダが開き、そのファイルが選ばれる
    Open-RowMenu 'a.txt'
    Press-OpenItem
    Check '2) a file row opens the parent folder' (Stays-Open $d)
    $selected = @(Explorer-Windows $d | ForEach-Object { $_.Document.SelectedItems() | ForEach-Object { $_.Path } })
    Check "2) the file is selected in Explorer ($selected)" ($selected -contains "$d\a.txt")
    Close-Explorer $d
    Set-Foreground

    # ── 3) タブを右クリック → タブのフォルダが開く
    $tab = Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*TabViewModel*' -and $_.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected } | Select-Object -First 1
    $p = Center $tab
    Right-ClickAt $p[0] $p[1]
    Press-OpenItem
    Check '3) the tab menu opens the folder of the tab' (Stays-Open $d)
    Close-Explorer $d
    Set-Foreground

    # ── 4) 「ファイル」メニュー(選択がファイルなら、表示中のフォルダ)
    (Find-AppMenuItem 'ファイル(F)').GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 900
    Press-OpenItem
    Check '4) the File menu opens the shown folder' (Stays-Open $d)
    Close-Explorer $d
    Set-Foreground

    Check '5) no tab was added by capturing' (@(Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*TabViewModel*' }).Count -eq $tabs)

    # ── 6) 対照: KT_Explorer を通さずに開いた窓は、取り込まれて閉じる(上の確認が、取り込みオンの状態でのものであること)
    Start-Process explorer.exe "`"$d\sub`""
    $added = Wait-Until { @(Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*TabViewModel*' }).Count -gt $tabs } 10000 300
    Check '6) a window opened outside KT_Explorer is captured' ($added -and (Wait-Until { (Explorer-Windows "$d\sub").Count -eq 0 } 5000 200))
}
catch {
    Write-Output "error: $($_.Exception.Message)`n$($_.ScriptStackTrace)"
    throw
}
finally {
    Stop-KtApp
    Close-Explorer $d
    Close-Explorer "$d\sub"
    Remove-TestDir $d
}
Show-Result
