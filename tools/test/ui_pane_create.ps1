# 指定ペインの作成ダイアログの画面テスト: 「既存タブから選択」(チェックを 2〜3 個付けて「作成」)と、「フォルダを指定」(2〜3 個入力して「作成」)。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\ui_pane_create.ps1'
# 操作するのは %TEMP%\kt_test_ui_pane_create の中だけ。KT_Explorer が起動中なら、閉じてからテストする(ユーザーの指示)。
# 変更はアプリの中だけ(終了時の保存は走らない)。
. (Join-Path $PSScriptRoot 'common.ps1')

$d = New-TestDir 'kt_test_ui_pane_create'
foreach ($n in 'a', 'b', 'c') { New-Item -ItemType Directory (Join-Path $d $n) | Out-Null }

function Find-Dialog([string]$title) {
    $A = $global:Kt.A
    for ($i = 0; $i -lt 20; $i++) {
        $byName = New-Object Windows.Automation.PropertyCondition($A::NameProperty, $title)
        $w = $global:Kt.Root.FindFirst('Children', (New-Object Windows.Automation.AndCondition($global:Kt.PidCond, $byName)))
        if (-not $w) { $w = $global:Kt.Win.FindFirst('Descendants', $byName) }
        if ($w) { return $w }
        Start-Sleep -Milliseconds 300
    }
}
function Dlg-Button($dlg, [string]$name) {
    $A = $global:Kt.A
    $dlg.FindFirst('Descendants', (New-Object Windows.Automation.AndCondition(
        (New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::Button)),
        (New-Object Windows.Automation.PropertyCondition($A::NameProperty, $name)))))
}
function Dlg-ById($dlg, [string]$id) {
    $A = $global:Kt.A
    $dlg.FindFirst('Descendants', (New-Object Windows.Automation.PropertyCondition($A::AutomationIdProperty, $id)))
}
function Dlg-CheckBoxes($dlg) {
    $A = $global:Kt.A
    @($dlg.FindAll('Descendants', (New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::CheckBox))))
}
function Open-SpecifyMenu([string]$item) {
    Set-Foreground
    $b = Find-All 'Button' | Where-Object { $_.Current.Name -like '指定ペイン*' } | Select-Object -First 1
    if (-not $b) { Stop-Test 'the specify-pane button was not found' }
    $b.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 900
    $m = Find-AppMenuItem $item
    if (-not $m) { Stop-Test "menu item '$item' not found" }
    $m.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200
}
function Pane-Tab-Count { @(Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*PaneTab*' }).Count }
function Press($button) { $button.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 900 }
function Is-On($cb) { $cb.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Current.ToggleState -eq 'On' }

try {
    Start-KtApp
    # 準備: 3 つのタブ(a、b、c)。最後に開いた c のタブが選択された状態にする
    Move-To "$d\a"
    Set-Foreground; Send-Keys '^t' 700; Move-To "$d\b"
    Set-Foreground; Send-Keys '^t' 700; Move-To "$d\c"
    $panes0 = Pane-Tab-Count

    # 同じフォルダ(c)のタブを 2 つにする(OneDrive のように、同じ場所のタブが複数ある状態)
    Set-Foreground; Send-Keys '^t' 700; Move-To "$d\c"
    $panes0 = Pane-Tab-Count

    # ── 1) 既存タブから選択: 最初は、何もチェックされていない(現在のタブも) → 「作成」は押せない
    Open-SpecifyMenu '既存タブから選択…'
    $dlg = Find-Dialog '指定ペイン: 既存タブから選択'
    if (-not $dlg) { Stop-Test 'the tab-selection dialog did not open' }
    $create = Dlg-Button $dlg '作成'
    $boxes = Dlg-CheckBoxes $dlg
    $mine = @($boxes | Where-Object { $_.Current.Name -like "*kt_test_ui_pane_create\a*" -or $_.Current.Name -like "*kt_test_ui_pane_create\b*" -or $_.Current.Name -like "*kt_test_ui_pane_create\c*" })
    Check "1) the dialog lists the open tabs with check boxes (test tabs: $($mine.Count))" ($mine.Count -ge 3)
    $cb = @{}; foreach ($x in $mine) { foreach ($k in 'a', 'b', 'c') { if ($x.Current.Name -like "*kt_test_ui_pane_create\$k  *" -or $x.Current.Name -like "*kt_test_ui_pane_create\$k") { $cb[$k] = $x } } }
    $checked = @($boxes | Where-Object { Is-On $_ })
    Check "1) nothing is checked at first, even with the same folder open in two tabs (checked: $($checked.Count)), and `"作成`" is disabled" (($checked.Count -eq 0) -and (-not $create.Current.IsEnabled))

    # ── 2) 1 個だけでは押せず、2 個チェックすると「作成」が押せる
    $cb['c'].GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Toggle(); Start-Sleep -Milliseconds 600
    Check '2) with only one tab checked, "作成" stays disabled' (-not $create.Current.IsEnabled)
    $cb['a'].GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Toggle(); Start-Sleep -Milliseconds 600
    Check '2) with two tabs checked, "作成" is enabled' ($create.Current.IsEnabled)

    # ── 3) 3 個チェック → 「作成」は押せて、残りのタブ(4 個目)はチェックできなくなる
    $cb['b'].GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Toggle(); Start-Sleep -Milliseconds 600
    $others = @($boxes | Where-Object { -not (Is-On $_) })
    Check '3) with three checked, "作成" is enabled' ($create.Current.IsEnabled)
    Check "3) with three checked, the unchecked ones (if any) are disabled ($($others.Count))" ((@($others | Where-Object { $_.Current.IsEnabled }).Count) -eq 0)

    # ── 4) 3 個 → 1 つ外して 2 個にして、「作成」: ペインタブができる(a と c の 2 ペイン)
    $cb['b'].GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Toggle(); Start-Sleep -Milliseconds 600
    Press $create
    Start-Sleep -Milliseconds 800
    Check "4) pressing 作成 adds a pane tab ($panes0 -> $(Pane-Tab-Count))" ((Pane-Tab-Count) -eq $panes0 + 1)
    Check '4) the dialog closed' (-not (Find-Dialog '指定ペイン: 既存タブから選択' | Where-Object { $_ }))

    # ── 5) フォルダを指定: 1 つだけでは「作成」が押せない
    Open-SpecifyMenu 'フォルダを指定…'
    $dlg = Find-Dialog '指定ペイン: フォルダを指定'
    if (-not $dlg) { Stop-Test 'the folder dialog did not open' }
    $create = Dlg-Button $dlg '作成'
    $f1 = Dlg-ById $dlg 'PaneFolder1'; $f2 = Dlg-ById $dlg 'PaneFolder2'; $f3 = Dlg-ById $dlg 'PaneFolder3'
    Check '5) the folder dialog has three boxes, and "作成" is disabled at first' ($f1 -and $f2 -and $f3 -and (-not $create.Current.IsEnabled))
    $f1.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue("$d\a"); Start-Sleep -Milliseconds 500
    Check '5) one folder is not enough ("作成" stays disabled)' (-not $create.Current.IsEnabled)

    # ── 6) 2 つ目 → 押せる。存在しない 3 つ目 → 押せなくなる。消すと、また押せる
    $f2.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue("$d\b"); Start-Sleep -Milliseconds 500
    Check '6) two folders -> "作成" is enabled' ($create.Current.IsEnabled)
    $f3.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue("$d\nope"); Start-Sleep -Milliseconds 500
    Check '6) a folder that does not exist disables "作成"' (-not $create.Current.IsEnabled)
    $f3.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue("$d\c"); Start-Sleep -Milliseconds 500
    Check '6) three existing folders -> "作成" is enabled' ($create.Current.IsEnabled)

    # ── 7) 「作成」: ペインタブが、もう 1 つできる
    $before = Pane-Tab-Count
    Press $create
    Start-Sleep -Milliseconds 800
    Check "7) pressing 作成 adds another pane tab ($before -> $(Pane-Tab-Count))" ((Pane-Tab-Count) -eq $before + 1)

    # ── 8) キャンセルでは、何も作られない
    Open-SpecifyMenu 'フォルダを指定…'
    $dlg = Find-Dialog '指定ペイン: フォルダを指定'
    (Dlg-ById $dlg 'PaneFolder1').GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue("$d\a")
    (Dlg-ById $dlg 'PaneFolder2').GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern).SetValue("$d\b"); Start-Sleep -Milliseconds 400
    $before = Pane-Tab-Count
    Press (Dlg-Button $dlg 'キャンセル')
    Start-Sleep -Milliseconds 600
    Check "8) cancel creates nothing ($before -> $(Pane-Tab-Count))" ((Pane-Tab-Count) -eq $before)

    # ── 右クリックから「既存タブから選択」: 右クリックしたフォルダが先頭(1 番目のペイン)で、チェック済み
    $header = 'ペインを作成(既存タブから選択)(S)…'
    $title = '指定ペイン: 既存タブから選択'
    function Right-ClickAt([int]$x, [int]$y) {
        Assert-AppForeground
        [void][KtWin]::SetCursorPos($x, $y); Start-Sleep -Milliseconds 400
        [KtWin]::mouse_event(8, 0, 0, 0, [UIntPtr]::Zero); [KtWin]::mouse_event(16, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 900
    }
    function Open-FromContext($el, [int]$dx) {
        $r = $el.Current.BoundingRectangle
        Right-ClickAt ([int]$r.X + $dx) ([int]($r.Y + [Math]::Min($r.Height / 2, 11)))
        $m = Find-AppMenuItem $header
        if (-not $m) { Stop-Test 'the right-click item was not found' }
        $m.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1200
        $w = Find-Dialog $title
        if (-not $w) { Stop-Test 'the dialog did not open from the context menu' }
        $w
    }
    function Cancel-Dialog($dlg) { Press (Dlg-Button $dlg 'キャンセル'); Start-Sleep -Milliseconds 500 }

    Set-Foreground; Send-Keys '^t' 700; Move-To $d
    # ボタンから開いたときの行の数(= フォルダタブの数)
    Open-SpecifyMenu '既存タブから選択…'
    $dlg = Find-Dialog $title
    $tabRows = (Dlg-CheckBoxes $dlg).Count
    Cancel-Dialog $dlg

    # ── 9) 一覧のフォルダを右クリック
    $byName = New-Object Windows.Automation.PropertyCondition($global:Kt.A::NameProperty, 'a')
    $row = Find-All 'DataItem' | Where-Object { $_.FindFirst('Descendants', $byName) } | Select-Object -First 1
    if (-not $row) { Stop-Test 'the folder row was not found' }
    $dlg = Open-FromContext $row 40
    $boxes = Dlg-CheckBoxes $dlg
    $create = Dlg-Button $dlg '作成'
    Check "9) from a list folder: one more row than the tabs ($($boxes.Count) / $tabRows)" ($boxes.Count -eq $tabRows + 1)
    Check '9) the first row is that folder and the only checked one; "作成" needs one more' (($boxes[0].Current.Name -like "*—  $d\a") -and (Is-On $boxes[0]) -and (@($boxes | Where-Object { Is-On $_ }).Count -eq 1) -and (-not $create.Current.IsEnabled))
    $other = $boxes | Where-Object { $_.Current.Name -like "*—  $d\b" } | Select-Object -First 1
    $other.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern).Toggle(); Start-Sleep -Milliseconds 500
    $before = Pane-Tab-Count
    Press $create; Start-Sleep -Milliseconds 800
    # ペインタブの名前は、ペインの順に「a │ b」と並ぶ
    $selected = Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*PaneTab*' -and $_.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected } | Select-Object -First 1
    $isText = New-Object Windows.Automation.PropertyCondition($global:Kt.A::ControlTypeProperty, [Windows.Automation.ControlType]::Text)
    $texts = @(if ($selected) { $selected.FindAll('Descendants', $isText) | ForEach-Object { $_.Current.Name } })
    Check "9) 作成 adds a pane tab whose 1st pane is that folder ($($texts -join ' / '))" (((Pane-Tab-Count) -eq $before + 1) -and ($texts -contains 'a │ b'))

    # ── 10) ツリーのフォルダを右クリック(表示中のフォルダ = ツリーで選択中の項目)
    Set-Foreground; Send-Keys '^t' 700; Move-To $d
    $node = Get-SelectedTreeItem
    if (-not $node) { Stop-Test 'no selected tree item' }
    $dlg = Open-FromContext $node 40
    $boxes = Dlg-CheckBoxes $dlg
    Check "10) from the tree: that folder is first and checked ($($boxes[0].Current.Name))" (($boxes[0].Current.Name -like "*—  $d") -and (Is-On $boxes[0]))
    Cancel-Dialog $dlg

    # ── 11) タブを右クリック: そのタブの行が先頭へ移る(行は増えない)
    Set-Foreground
    $tab = Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*FolderTabViewModel*' -and $_.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected } | Select-Object -First 1
    if (-not $tab) { Stop-Test 'the selected tab was not found' }
    Open-SpecifyMenu '既存タブから選択…'
    $dlg = Find-Dialog $title
    $tabRows = (Dlg-CheckBoxes $dlg).Count
    Cancel-Dialog $dlg
    $r = $tab.Current.BoundingRectangle
    $dlg = Open-FromContext $tab ([int]($r.Width / 2))
    $boxes = Dlg-CheckBoxes $dlg
    Check "11) from a tab: its row is first and checked, no extra row ($($boxes.Count) / $tabRows)" (($boxes.Count -eq $tabRows) -and ($boxes[0].Current.Name -like "*—  $d") -and (Is-On $boxes[0]) -and (@($boxes | Where-Object { Is-On $_ }).Count -eq 1))
    Cancel-Dialog $dlg

    # ── タブをクリックして選ぶ。タブが画面の外へ出ないように、起動し直してから
    Stop-KtApp
    Start-KtApp
    Move-To "$d\a"
    Set-Foreground; Send-Keys '^t' 700; Move-To "$d\b"
    Set-Foreground; Send-Keys '^t' 700; Move-To "$d\c"

    function Tab-Items { @(Find-All 'ListItem' | Where-Object { $_.Current.Name -like '*TabViewModel*' }) }
    function Tab-Texts($tab) {
        $isText = New-Object Windows.Automation.PropertyCondition($global:Kt.A::ControlTypeProperty, [Windows.Automation.ControlType]::Text)
        @($tab.FindAll('Descendants', $isText) | ForEach-Object { $_.Current.Name })
    }
    function Tab-Of([string]$title) { Tab-Items | Where-Object { (Tab-Texts $_) -ccontains $title } | Select-Object -First 1 }
    function Number-Of([string]$title) { "$(Tab-Texts (Tab-Of $title) | Where-Object { $_ -match '^[123]$' })" }
    function Mouse-Tab([string]$title, [int]$down, [int]$up) {
        $r = (Tab-Of $title).Current.BoundingRectangle
        Assert-AppForeground
        [void][KtWin]::SetCursorPos([int]($r.X + $r.Width / 2), [int]($r.Y + $r.Height / 2)); Start-Sleep -Milliseconds 300
        [KtWin]::mouse_event($down, 0, 0, 0, [UIntPtr]::Zero); [KtWin]::mouse_event($up, 0, 0, 0, [UIntPtr]::Zero)
        Start-Sleep -Milliseconds 600
    }
    function Click-Tab([string]$title) { Mouse-Tab $title 2 4 }
    function Pick-Text { $t = Find-ById 'PickText'; if ($t) { $t.Current.Name } else { '' } }

    # ── 12) 「指定ペイン」→「タブをクリックして選択」
    $before = Pane-Tab-Count
    Open-SpecifyMenu 'タブをクリックして選択'
    $create = Find-ById 'PickCreateButton'
    Check "12) the guide bar appears and 作成 is disabled ($(Pick-Text))" (((Pick-Text) -like '*選択 0 / 3') -and $create -and (-not $create.Current.IsEnabled))
    Click-Tab 'b'; Click-Tab 'a'
    Check "12) numbers follow the click order (b=$(Number-Of 'b') a=$(Number-Of 'a'))" (((Number-Of 'b') -eq '1') -and ((Number-Of 'a') -eq '2') -and (Find-ById 'PickCreateButton').Current.IsEnabled)
    Check "12) clicking a tab shows its contents (path: $(Get-PathText))" ((Get-PathText) -eq "$d\a")
    Click-Tab 'b'
    Check "12) going back to a picked tab shows it and keeps the number (b=$(Number-Of 'b'), path: $(Get-PathText))" (((Number-Of 'b') -eq '1') -and ((Get-PathText) -eq "$d\b"))
    Click-Tab 'b'
    Check "12) clicking the shown tab again removes its number (b=$(Number-Of 'b') a=$(Number-Of 'a'))" (((Number-Of 'b') -eq '') -and ((Number-Of 'a') -eq '1'))
    Click-Tab 'a'; Click-Tab 'a'; Click-Tab 'b'; Click-Tab 'a'   # a を外して、b → a の順に選び直す
    Check "12) picked again in the order b, a (b=$(Number-Of 'b') a=$(Number-Of 'a'))" (((Number-Of 'b') -eq '1') -and ((Number-Of 'a') -eq '2'))

    # ── 13) 選んでいる間は、中クリックで閉じず、右クリックのメニューも出ない
    $count = (Tab-Items).Count
    Mouse-Tab 'b' 0x20 0x40
    Mouse-Tab 'b' 8 16
    Check '13) middle click does not close, right click shows no menu' (((Tab-Items).Count -eq $count) -and (-not (Find-AppMenuItem 'タブを閉じる')))

    # ── 14) 「作成」: クリックした順(b │ a)のペインタブ
    Press (Find-ById 'PickCreateButton')
    $names = Tab-Items | Where-Object { (Tab-Texts $_) -contains 'b │ a' }
    Check '14) 作成 adds the panes in the clicked order and leaves the mode' (((Pane-Tab-Count) -eq $before + 1) -and [bool]$names -and (-not (Find-ById 'PickText')))

    # ── 15) 一覧のフォルダを右クリック → 1 番目に入る。Esc でやめる
    Set-Foreground; Send-Keys '^t' 700; Move-To $d
    $row = Find-All 'DataItem' | Where-Object { $_.FindFirst('Descendants', $byName) } | Select-Object -First 1
    if (-not $row) { Stop-Test 'the folder row was not found' }
    $r = $row.Current.BoundingRectangle
    Right-ClickAt ([int]$r.X + 40) ([int]($r.Y + $r.Height / 2))
    $m = Find-AppMenuItem 'ペインを作成(タブをクリックして選択)(K)'
    if (-not $m) { Stop-Test 'the pick-by-click item was not found' }
    $m.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 900
    Check "15) from a list folder, that folder is number 1 ($(Pick-Text))" ((Pick-Text) -like '*選択 1 / 3(1: a)')
    Click-Tab 'c'
    Check "15) the next tab is number 2 ($(Number-Of 'c'))" ((Number-Of 'c') -eq '2')
    Send-Keys '{ESC}' 700
    Check '15) Esc leaves the mode and clears the numbers' ((-not (Find-ById 'PickText')) -and ((Number-Of 'c') -eq ''))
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
