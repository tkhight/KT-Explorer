# 右クリックのメニューを開いたまま、別のタブ(グループタブ)を押しても、並びが入れ替わらないことの画面テスト。
# 押したまま数ピクセル動かす(普通のクリックの手ぶれ)。ドラッグでの並べ替えが、引き続き働くことも確かめる。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\ui_tab_menu_click.ps1'
# 操作するのは %TEMP%\kt_test_ui_tab_menu の中だけ。KT_Explorer が起動中なら、閉じてからテストする(ユーザーの指示)。
# 変更はアプリの中だけ(終了時の保存は走らない)。マウスは実際に動かす(テスト中は触らない)。
. (Join-Path $PSScriptRoot 'common.ps1')

$d = New-TestDir 'kt_test_ui_tab_menu'
foreach ($n in 'taba', 'tabb', 'tabc') { New-Item -ItemType Directory (Join-Path $d $n) | Out-Null }

function Get-Items([string]$like) {
    $A = $global:Kt.A
    @(Find-All 'ListItem' | Where-Object { $_.Current.Name -like $like } | Sort-Object { $_.Current.BoundingRectangle.X } | ForEach-Object {
        $t = $_.FindFirst('Descendants', (New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::Text)))
        [pscustomobject]@{ Item = $_; Name = if ($t) { $t.Current.Name } else { '' } }
    })
}
function Get-Tabs { Get-Items '*TabViewModel*' }
function Get-Groups { Get-Items '*TabGroup*' }
function Tab-Names { (Get-Tabs | ForEach-Object { $_.Name }) -join ',' }
function Group-Names { (Get-Groups | ForEach-Object { $_.Name }) -join ',' }
function Tab([string]$name) { (Get-Tabs | Where-Object { $_.Name -eq $name } | Select-Object -First 1).Item }
function Center($el) { $r = $el.Current.BoundingRectangle; @([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2)) }
function Right-ClickAt([int]$x, [int]$y) {
    Assert-AppForeground
    [void][KtWin]::SetCursorPos($x, $y); Start-Sleep -Milliseconds 400
    [KtWin]::mouse_event(8, 0, 0, 0, [UIntPtr]::Zero); [KtWin]::mouse_event(16, 0, 0, 0, [UIntPtr]::Zero)
    Start-Sleep -Milliseconds 900
}
# 左ボタンを押し、押したまま 2 ピクセルほど動かして、離す(ドラッグにはならない大きさの手ぶれ)
function Press-Shaky($el) {
    $p = Center $el
    Assert-AppForeground
    [void][KtWin]::SetCursorPos($p[0], $p[1]); Start-Sleep -Milliseconds 400
    [KtWin]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 250
    foreach ($dx in 2, 0, 2, 0) { [void][KtWin]::SetCursorPos($p[0] + $dx, $p[1]); [KtWin]::mouse_event(1, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 120 }
    [KtWin]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 900
}
# 一覧の中(列見出しの下)を右クリックして、一覧の右クリックメニューを出す
function Open-ListMenu {
    $hdr = Find-All 'HeaderItem' | Where-Object { $_.Current.BoundingRectangle.Width -gt 20 } | Select-Object -First 1
    if (-not $hdr) { Stop-Test 'a column header was not found' }
    $r = $hdr.Current.BoundingRectangle
    Right-ClickAt ([int]$r.X + 40) ([int]($r.Y + $r.Height) + 80)
}

try {
    Start-KtApp
    Move-To "$d\taba"
    foreach ($n in 'tabb', 'tabc') {
        (Find-ById 'NewTabButton').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 900
        Move-To "$d\$n"
    }
    $order = Tab-Names
    if (-not ($order -like '*taba,tabb,tabc')) { Stop-Test "tabs were not prepared ($order)" }

    # ── 0) ドラッグでの並べ替えは働く(選択していないタブを、2 つ左へ。そのあと元の並びに戻す)
    function Drag-Tab([string]$name, [string]$onto) {
        $from = Center (Tab $name); $to = Center (Tab $onto)
        Assert-AppForeground
        [void][KtWin]::SetCursorPos($from[0], $from[1]); Start-Sleep -Milliseconds 400
        [KtWin]::mouse_event(2, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 200
        for ($i = 1; $i -le 8; $i++) { [void][KtWin]::SetCursorPos([int]($from[0] + ($to[0] - $from[0]) * $i / 8), $from[1]); [KtWin]::mouse_event(1, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 80 }
        Start-Sleep -Milliseconds 250
        [KtWin]::mouse_event(4, 0, 0, 0, [UIntPtr]::Zero); Start-Sleep -Milliseconds 800
    }
    Click-Element (Tab 'taba')
    Drag-Tab 'tabc' 'taba'
    Check "0) dragging an unselected tab reorders ($(Tab-Names))" ((Tab-Names) -like '*tabc,taba,tabb')
    Drag-Tab 'tabc' 'tabb'
    Check "0) dragging it back restores the order ($(Tab-Names))" ((Tab-Names) -eq $order)

    # ── 1) タブをクリック → 一覧の右クリックメニューを開いたまま、別のタブを押す
    Click-Element (Tab 'taba')
    Open-ListMenu
    Press-Shaky (Tab 'tabc')
    Check "1) list menu open, then pressing another tab keeps the order ($(Tab-Names))" ((Tab-Names) -eq $order)
    Send-Keys '{ESC}' 500

    # ── 2) タブの右クリックメニューを開いたまま、別のタブを押す
    Click-Element (Tab 'taba')
    $order = Tab-Names   # 項目ごとに、直前の並びと比べる
    $p = Center (Tab 'tabb')
    Right-ClickAt $p[0] $p[1]
    Press-Shaky (Tab 'tabc')
    Check "2) tab menu open, then pressing another tab keeps the order ($(Tab-Names))" ((Tab-Names) -eq $order)
    Send-Keys '{ESC}' 500

    # ── 3) グループタブも同じ
    (Find-ById 'AddGroupButton').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 900
    Send-Text 'GrpZ'; Send-Keys '{ENTER}' 900
    $groups = Group-Names
    Click-Element (Get-Groups)[0].Item
    Open-ListMenu
    Press-Shaky (Get-Groups)[1].Item
    Check "3) list menu open, then pressing another group keeps the order ($(Group-Names))" ((Group-Names) -eq $groups)
    Send-Keys '{ESC}' 500

    # ── 4) グループを切り替えて戻った直後も、ドラッグで並べ替えられる
    Click-Element (Get-Groups | Where-Object { $_.Name -ne 'GrpZ' } | Select-Object -First 1).Item
    $before = Tab-Names
    Drag-Tab 'tabc' 'taba'
    Check "4) dragging a tab right after switching groups reorders ($before -> $(Tab-Names))" ((Tab-Names) -like '*tabc,taba,tabb')
}
catch {
    Write-Output "error: $($_.Exception.Message)`n$($_.ScriptStackTrace)"
    throw
}
finally {
    Stop-KtApp
    Remove-TestDir $d
}
Show-Result
