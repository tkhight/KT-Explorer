# 一覧でフォルダを作ったとき、ツリーに反映されること、そのフォルダを開くとツリーの選択が追従することの画面テスト。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\ui_tree_follow.ps1'
# 操作するのは %TEMP%\kt_test_ui_tree_follow の中だけ。KT_Explorer が起動中なら、閉じてからテストする(ユーザーの指示)。
# マウスは実際に動かす(テスト中は触らない)。
. (Join-Path $PSScriptRoot 'common.ps1')

$d = New-TestDir 'kt_test_ui_tree_follow'
New-Item -ItemType Directory "$d\parent\old" | Out-Null

function Item-Text($item) {
    $t = $item.FindFirst('Children', (New-Object Windows.Automation.PropertyCondition($global:Kt.A::ControlTypeProperty, [Windows.Automation.ControlType]::Text)))
    if (-not $t) { $t = $item.FindFirst('Descendants', (New-Object Windows.Automation.PropertyCondition($global:Kt.A::ControlTypeProperty, [Windows.Automation.ControlType]::Text))) }
    if ($t) { $t.Current.Name } else { '' }
}
function Selected-TreeName { $s = Get-SelectedTreeItem; if ($s) { Item-Text $s } else { '' } }
# 選択中のツリーの項目の、直下の子の名前
function Selected-TreeChildren {
    $s = Get-SelectedTreeItem
    if (-not $s) { return '' }
    (@($s.FindAll('Children', (New-Object Windows.Automation.PropertyCondition($global:Kt.A::ControlTypeProperty, [Windows.Automation.ControlType]::TreeItem)))) | ForEach-Object { Item-Text $_ }) -join ','
}

try {
    Start-KtApp
    Move-To "$d\parent"
    [void](Wait-Until { (Selected-TreeName) -eq 'parent' } 15000 300)
    if ((Selected-TreeName) -ne 'parent') { Stop-Test "the tree did not select the test folder (selected '$(Selected-TreeName)')" }

    # ツリーの parent を展開しておく(中の old が見える状態)。
    # 名前を確かめた直後でも、取り直すと選択中の項目が一瞬取れないことがある(推定: ツリーの仮想化で、要素が使い回される)ので、取れるまで待つ
    $global:ktSel = $null; $global:ktMiss = 0
    [void](Wait-Until { $global:ktSel = Get-SelectedTreeItem; if ($global:ktSel) { $true } else { $global:ktMiss++; $false } } 10000 200)
    if ($global:ktMiss) { Write-Output "note: the selected tree item could not be read $($global:ktMiss) time(s)" }
    if (-not $global:ktSel) { Stop-Test "the selected tree item was lost (tree items: $(@(Find-All 'TreeItem').Count))" }
    $global:ktSel.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 800
    if ((Selected-TreeChildren) -ne 'old') { Stop-Test "unexpected tree children '$(Selected-TreeChildren)'" }

    # ── 1) 一覧の右クリック → 新規作成 → フォルダー
    $hdr = Find-All 'HeaderItem' | Where-Object { $_.Current.BoundingRectangle.Width -gt 20 } | Select-Object -First 1
    if (-not $hdr) { Stop-Test 'a column header was not found' }
    $r = $hdr.Current.BoundingRectangle
    Assert-AppForeground
    [void][KtWin]::SetCursorPos([int]$r.X + 60, [int]($r.Y + $r.Height) + 150); Start-Sleep -Milliseconds 400
    [KtWin]::mouse_event(8, 0, 0, 0, [UIntPtr]::Zero); [KtWin]::mouse_event(16, 0, 0, 0, [UIntPtr]::Zero)
    [void](Wait-Until { [bool](Find-AppMenuItem '新規作成(W)') } 4000 150)
    $m = Find-AppMenuItem '新規作成(W)'
    if (-not $m) { Stop-Test 'the list menu did not open' }
    $m.GetCurrentPattern([Windows.Automation.ExpandCollapsePattern]::Pattern).Expand(); Start-Sleep -Milliseconds 600
    (Find-AppMenuItem 'フォルダー(F)').GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern).Invoke()
    [void](Wait-Until { $e = Get-InlineEdit; $e -and $e.Current.HasKeyboardFocus } 5000 150)
    $e = Get-InlineEdit
    if (-not $e -or -not $e.Current.HasKeyboardFocus) { Stop-Test 'the name box did not appear in the list' }
    Send-Text 'made'; Send-Keys '{ENTER}' 1500
    Check '1) the folder is created on disk' (Test-Path -LiteralPath "$d\parent\made")
    [void](Wait-Until { (Selected-TreeChildren) -eq 'made,old' } 5000 200)
    Check "1) the tree shows the folder created in the list (children: $(Selected-TreeChildren))" ((Selected-TreeChildren) -eq 'made,old')

    # ── 2) 作ったフォルダを一覧で開くと、ツリーの選択が追従する
    Send-Keys '{ENTER}' 1000
    [void](Wait-Until { (Get-PathText) -eq "$d\parent\made" } 4000 150)
    if ((Get-PathText) -ne "$d\parent\made") { Stop-Test "the list did not open the folder (path '$(Get-PathText)')" }
    [void](Wait-Until { (Selected-TreeName) -eq 'made' } 5000 200)
    Check "2) the tree follows into the new folder (selected: $(Selected-TreeName))" ((Selected-TreeName) -eq 'made')
}
finally {
    Stop-KtApp
    Remove-TestDir $d
}
Show-Result
