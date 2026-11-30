# メニューバーの「ファイル」の画面テスト: 項目が並ぶこと、新規作成(フォルダー・テキスト ドキュメント)が表示中のフォルダに作られること、プロパティの画面が出ること。
# ターミナル・WinMerge は外部のアプリが起動し、「アプリケーションの終了」は、終了時にユーザーの設定ファイルを書き換えるため、ここでは押さない(項目の有無と、使える状態かだけを見る)。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\ui_menu_file.ps1'
# 操作するのは %TEMP%\kt_test_ui_menu_file の中だけ。KT_Explorer が起動中なら、閉じてからテストする(ユーザーの指示)。
. (Join-Path $PSScriptRoot 'common.ps1')

$d = New-TestDir 'kt_test_ui_menu_file'
Set-Content -LiteralPath (Join-Path $d 'a.txt') -Value 'x'

function Open-FileMenu {
    Set-Foreground
    $m = Find-AppMenuItem 'ファイル(F)'
    if (-not $m) { Stop-Test 'File menu not found' }
    $m.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 800
}
function Close-Menus { Send-Keys '{ESC}' 500; Send-Keys '{ESC}' 500 }

try {
    Start-KtApp
    Move-To $d

    # ── 0) メニューバーの大項目の並び: ファイル / 編集 / 表示 / お気に入り / 履歴 / ツール / ヘルプ(左から右の順)
    $tops = @('ファイル(F)', '編集(E)', '表示(V)', 'お気に入り(A)', '履歴(R)', 'ツール(T)', 'ヘルプ(H)') | ForEach-Object { Find-AppMenuItem $_ }
    $found = @($tops | Where-Object { $_ }).Count
    $xs = @($tops | Where-Object { $_ } | ForEach-Object { $_.Current.BoundingRectangle.X })
    $ordered = $true; for ($i = 1; $i -lt $xs.Count; $i++) { if ($xs[$i] -le $xs[$i - 1]) { $ordered = $false } }
    Check "0) the menu bar has the seven top-level menus, in order (found $found)" (($found -eq 7) -and $ordered)

    # ── 1) 項目が並び、使える状態
    Open-FileMenu
    foreach ($name in 'ターミナルで開く(T)', 'WinMerge(M)', '新規作成(N)', 'プロパティ(R)', 'アプリケーションの終了(X)') {
        $item = Find-AppMenuItem $name
        Check "1) File menu has '$name' and it is enabled" ($item -and $item.Current.IsEnabled)
    }
    Close-Menus

    # ── 2) 新規作成 → フォルダー
    Open-FileMenu
    $new = Find-AppMenuItem '新規作成(N)'
    $new.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 700
    $folder = Find-AppMenuItem 'フォルダー(F)'
    if (-not $folder) { Stop-Test 'New > Folder not found' }
    $folder.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1800
    Check '2) New > Folder creates "新しいフォルダー" in the shown folder' (Test-Path -LiteralPath (Join-Path $d '新しいフォルダー') -PathType Container)
    Send-Keys '{ESC}' 700   # 名前の入力を、既定の名前のまま閉じる

    # ── 3) 新規作成 → テキスト ドキュメント
    Open-FileMenu
    $new = Find-AppMenuItem '新規作成(N)'
    $new.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 700
    $text = Find-AppMenuItem 'テキスト ドキュメント(T)'
    if (-not $text) { Stop-Test 'New > Text Document not found' }
    $text.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1800
    Check '3) New > Text Document creates "新しいテキスト ドキュメント.txt"' (Test-Path -LiteralPath (Join-Path $d '新しいテキスト ドキュメント.txt') -PathType Leaf)
    Send-Keys '{ESC}' 700

    # ── 4) 同じ操作をもう一度: 重複しない名前になる
    Open-FileMenu
    $new = Find-AppMenuItem '新規作成(N)'
    $new.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 700
    (Find-AppMenuItem 'フォルダー(F)').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke(); Start-Sleep -Milliseconds 1800
    Check '4) a second New > Folder gets a different name (no overwrite)' (@(Get-ChildItem -LiteralPath $d -Directory).Count -eq 2)
    Send-Keys '{ESC}' 700

    # ── 5) プロパティ: 表示中のフォルダ(何も選んでいない)の Windows のプロパティ画面が、このアプリから出る
    Move-To "$d\新しいフォルダー"
    Open-FileMenu
    (Find-AppMenuItem 'プロパティ(R)').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    # 画面の題名は「<名前>のプロパティ」。このアプリのウィンドウの中だけを探す(出ない場合のエラーの小窓は、題名が KT_Explorer)
    $title = '新しいフォルダーのプロパティ'
    $shown = Wait-Until { [bool](Find-AppMenuItem $title) } 5000 150
    Check "5) File > Properties opens the properties dialog '$title'" $shown
    if ($shown) {
        $dlg = Find-AppMenuItem $title
        $dlg.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close()
        [void](Wait-Until { -not (Find-AppMenuItem $title) } 3000 150)
    }

    # ── 6) 複数選択のプロパティ: 選んだ項目をまとめた画面(題名は「<名前>, ...のプロパティ」)が出る
    Move-To $d
    function Row([string]$name) {
        $A = $global:Kt.A
        Find-All 'DataItem' | Where-Object { $_.FindFirst('Descendants', (New-Object Windows.Automation.PropertyCondition($A::NameProperty, $name))) } | Select-Object -First 1
    }
    # 実際のマウスで、a.txt をクリックしてから、新しいフォルダーを Ctrl+クリック。2 件選ばれたことを確かめる
    function Click-Row($row) { $r = $row.Current.BoundingRectangle; Click-Point ([int]($r.X + 40)) ([int]($r.Y + $r.Height / 2)) }
    function Selected-Rows { @(Find-All 'DataItem' | Where-Object { $_.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern).Current.IsSelected }).Count }
    function Select-Two {
        $a = Row 'a.txt'; $f = Row '新しいフォルダー'
        if (-not $a -or -not $f) { Stop-Test 'the rows to select were not found' }
        Click-Row $a
        [KtWin]::keybd_event(0x11, 0, 0, [UIntPtr]::Zero)
        try { Click-Row $f } finally { [KtWin]::keybd_event(0x11, 0, 2, [UIntPtr]::Zero) }
        if ((Selected-Rows) -ne 2) { Stop-Test "two rows should be selected (selected: $(Selected-Rows))" }
        $f
    }
    function Properties-Dialog {
        $A = $global:Kt.A
        $isWindow = New-Object Windows.Automation.PropertyCondition($A::ControlTypeProperty, [Windows.Automation.ControlType]::Window)
        foreach ($w in $global:Kt.Root.FindAll('Children', $global:Kt.PidCond)) {
            foreach ($c in @($w) + @($w.FindAll('Descendants', $isWindow))) { if ($c.Current.Name -like '*のプロパティ') { return $c } }
        }
    }
    function Check-Combined([string]$from) {
        $shown = Wait-Until { [bool](Properties-Dialog) } 6000 200
        $dlg = Properties-Dialog
        $title = if ($dlg) { $dlg.Current.Name } else { '' }
        Check "6) $from with two items selected shows one combined dialog (title: '$title')" ($shown -and ($title -like '*, ...のプロパティ'))
        if ($dlg) {
            $texts = @($dlg.FindAll('Descendants', [Windows.Automation.Condition]::TrueCondition) | ForEach-Object { $_.Current.Name }) -join ' | '
            Write-Output "   (dialog texts: $(@($texts -split ' \| ' | Where-Object { $_ -match '数|サイズ|バイト' }) -join ' / '))"
            $dlg.GetCurrentPattern([Windows.Automation.WindowPattern]::Pattern).Close()
            [void](Wait-Until { -not (Properties-Dialog) } 3000 150)
        }
    }

    [void](Select-Two)
    Open-FileMenu
    (Find-AppMenuItem 'プロパティ(R)').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    Check-Combined 'File > Properties'

    $row = Select-Two
    $rc = $row.Current.BoundingRectangle
    Assert-AppForeground
    [void][KtWin]::SetCursorPos([int]($rc.X + 40), [int]($rc.Y + $rc.Height / 2)); Start-Sleep -Milliseconds 500
    [KtWin]::mouse_event(8, 0, 0, 0, [UIntPtr]::Zero); [KtWin]::mouse_event(16, 0, 0, 0, [UIntPtr]::Zero)
    [void](Wait-Until { [bool](Find-AppMenuItem 'その他のオプション(X)') } 4000 150)
    $item = Find-AppMenuItem 'プロパティ(R)'
    if (-not $item) { Stop-Test 'the context menu has no Properties item' }
    $item.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    Check-Combined 'right click > Properties'
}
finally {
    Stop-KtApp
    Remove-TestDir $d
}
Show-Result
