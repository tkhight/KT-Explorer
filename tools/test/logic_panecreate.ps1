# 指定ペインの作成(PaneRequest の条件・フォルダ入力の整理、MainViewModel.CreatePanes)のロジックの検証。画面は出さない。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\logic_panecreate.ps1'
# 操作するフォルダは %TEMP%\kt_test_panecreate の中だけ。
. (Join-Path $PSScriptRoot 'common.ps1')

if (-not (Test-Path -LiteralPath $global:Kt.Dll)) { Write-Output "ABORT: build not found: $($global:Kt.Dll)"; exit 2 }
Add-Type -AssemblyName PresentationFramework, WindowsBase, PresentationCore
$asm = [Reflection.Assembly]::LoadFrom($global:Kt.Dll)
$PR = $asm.GetType('KT_Explorer.Services.PaneRequest')

function Can([string[]]$texts) { [bool]$PR.GetMethod('CanCreateFromFolders').Invoke($null, [object[]]@(, [string[]]$texts)) }
function Clean([string[]]$texts) { $PR.GetMethod('CleanFolders').Invoke($null, [object[]]@(, [string[]]$texts)) }

$d = New-TestDir 'kt_test_panecreate'
try {
    New-Item -ItemType Directory "$d\a", "$d\b", "$d\c" | Out-Null

    Check 'count: 2 and 3 are valid, 1 and 4 are not' (($PR.GetMethod('IsValidCount').Invoke($null, @(2))) -and ($PR.GetMethod('IsValidCount').Invoke($null, @(3))) -and (-not $PR.GetMethod('IsValidCount').Invoke($null, @(1))) -and (-not $PR.GetMethod('IsValidCount').Invoke($null, @(4))))

    Check 'folders: two existing folders -> can create' (Can @("$d\a", "$d\b", ''))
    Check 'folders: three existing folders -> can create' (Can @("$d\a", "$d\b", "$d\c"))
    Check 'folders: only one folder -> cannot create' (-not (Can @("$d\a", '', '')))
    Check 'folders: nothing -> cannot create' (-not (Can @('', '', '')))
    Check 'folders: a missing folder blocks creating, even with two others' (-not (Can @("$d\a", "$d\b", "$d\nope")))
    Check 'folders: blank boxes in the middle are skipped (1st and 3rd)' (Can @("$d\a", '', "$d\c"))
    Check 'folders: quotes and spaces around a path are removed' (Can @("  `"$d\a`"  ", "$d\b", ''))

    $r = Clean @("$d\a", '', "$d\nope")
    Check 'clean: valid paths and the invalid slot numbers (slot 2, counted from 0)' ((@($r.Item1).Count -eq 1) -and (@($r.Item2).Count -eq 1) -and ($r.Item2[0] -eq 2))
    $r = Clean @("$d\a\", "$d\b", '')
    Check 'clean: a trailing backslash is normalised away' ($r.Item1[0] -eq "$d\a")

    # ── MainViewModel.CreatePanes(ペインタブが、カレントタブの右隣にできる)
    $MVM = $asm.GetType('KT_Explorer.ViewModels.MainViewModel')
    $AS = $asm.GetType('KT_Explorer.Services.AppState')
    $vm = [Activator]::CreateInstance($MVM, [object[]]@([Activator]::CreateInstance($AS)))
    $before = @($vm.SelectedGroup.Tabs).Count
    $list = [System.Collections.Generic.List[string]]::new(); $list.Add("$d\a"); $list.Add("$d\b")
    Check 'CreatePanes: two folders -> true' ($vm.CreatePanes($list) -eq $true)
    Check 'CreatePanes: a pane tab was added and selected, with the two folders' ((@($vm.SelectedGroup.Tabs).Count -eq $before + 1) -and ($vm.SelectedTab.GetType().Name -eq 'PaneTabViewModel') -and (@($vm.SelectedTab.Panes).Count -eq 2) -and ($vm.SelectedTab.Panes[0].Path -eq "$d\a") -and ($vm.SelectedTab.Panes[1].Path -eq "$d\b"))
    $one = [System.Collections.Generic.List[string]]::new(); $one.Add("$d\a")
    Check 'CreatePanes: one folder -> false, nothing added' (($vm.CreatePanes($one) -eq $false) -and (@($vm.SelectedGroup.Tabs).Count -eq $before + 1))
    $bad = [System.Collections.Generic.List[string]]::new(); $bad.Add("$d\a"); $bad.Add("$d\nope")
    Check 'CreatePanes: a missing folder -> false, nothing added' (($vm.CreatePanes($bad) -eq $false) -and (@($vm.SelectedGroup.Tabs).Count -eq $before + 1))
    $three = [System.Collections.Generic.List[string]]::new(); $three.Add("$d\a"); $three.Add("$d\b"); $three.Add("$d\c")
    Check 'CreatePanes: three folders -> true, three panes' (($vm.CreatePanes($three) -eq $true) -and (@($vm.SelectedTab.Panes).Count -eq 3))
    $four = [System.Collections.Generic.List[string]]::new(); $four.Add("$d\a"); $four.Add("$d\b"); $four.Add("$d\c"); $four.Add("$d\a")
    Check 'CreatePanes: four folders -> false' ($vm.CreatePanes($four) -eq $false)

    # ── 「既存タブから選択」の候補の並び(右クリックしたフォルダが 1 番目)
    $vm.OpenInNewTab("$d\a"); $vm.OpenInNewTab("$d\b")
    $tabB = $vm.SelectedTab
    $plain = @($vm.PaneCandidates())
    Check 'candidates: without a right-clicked folder, the folder tabs in order' (($plain.Count -eq @($vm.AllFolderTabs()).Count) -and ($plain[-1].Item3 -eq "$d\b"))
    $list1 = @($vm.PaneCandidates("$d\b", $tabB))
    Check 'candidates: a right-clicked tab moves to the top, not duplicated' (($list1.Count -eq $plain.Count) -and ($list1[0].Item3 -eq "$d\b") -and ($list1[1].Item3 -eq $plain[0].Item3))
    $list2 = @($vm.PaneCandidates("$d\c"))
    Check 'candidates: a right-clicked folder (list, tree) is added at the top, with the current group' (($list2.Count -eq $plain.Count + 1) -and ($list2[0].Item3 -eq "$d\c") -and ($list2[0].Item2 -eq 'c') -and ($list2[0].Item1 -eq $vm.SelectedGroup))
    $list3 = @($vm.PaneCandidates('C:\'))
    Check 'candidates: a drive root uses the path as its name' (($list3[0].Item2 -eq 'C:\') -and ($list3[0].Item3 -eq 'C:\'))

    # ── タブをクリックして選ぶ(選択モード)
    $vm.OpenInNewTab("$d\c"); $tabC = $vm.SelectedTab
    $vm.OpenInNewTab("$d\a"); $tabA = $vm.SelectedTab
    $vm.StartPanePick()
    Check 'pick: starts with nothing picked; cannot create' ($vm.IsPickingPanes -and (-not $vm.CanCreatePickedPanes) -and ($tabC.PickNumber -eq 0))
    $vm.TogglePanePick($tabC); $vm.TogglePanePick($tabA)
    Check 'pick: numbers follow the click order; two are enough' (($tabC.PickNumber -eq 1) -and ($tabA.PickNumber -eq 2) -and $vm.CanCreatePickedPanes)
    $vm.TogglePanePick($tabB); $vm.TogglePanePick($tabC)
    Check 'pick: unpicking renumbers the rest' (($tabC.PickNumber -eq 0) -and ($tabA.PickNumber -eq 1) -and ($tabB.PickNumber -eq 2))
    $vm.TogglePanePick($tabC); $fourth = $vm.SelectedGroup.Tabs[0]; $vm.TogglePanePick($fourth)
    Check 'pick: a fourth tab cannot be picked' (($tabC.PickNumber -eq 3) -and ($fourth.PickNumber -eq 0))
    $count = @($vm.SelectedGroup.Tabs).Count
    $vm.CloseTabCommand.Execute($tabB)
    Check 'pick: tabs are not closed while picking' (@($vm.SelectedGroup.Tabs).Count -eq $count)
    $groupBefore = $vm.SelectedGroup
    $vm.AddGroup('PICK'); $pickGroup = $vm.SelectedGroup
    $vm.SelectedGroup = $groupBefore
    Check 'pick: switching groups keeps the picks' (($tabA.PickNumber -eq 1) -and ($tabC.PickNumber -eq 3))
    Check 'pick: create -> panes in the picked order, the mode ends, numbers are cleared' (($vm.CreatePickedPanes()) -and (@($vm.SelectedTab.Panes).Count -eq 3) -and ($vm.SelectedTab.Panes[0].Path -eq "$d\a") -and ($vm.SelectedTab.Panes[1].Path -eq "$d\b") -and ($vm.SelectedTab.Panes[2].Path -eq "$d\c") -and ($vm.SelectedTab.Panes[0].SourceGroup -eq $groupBefore) -and (-not $vm.IsPickingPanes) -and ($tabA.PickNumber -eq 0))
    $paneTab = $vm.SelectedTab
    $vm.StartPanePick("$d\c"); $vm.TogglePanePick($paneTab)
    Check 'pick: from a folder (list, tree) it is number 1; a pane tab cannot be picked' (($vm.PanePickText -like '*1 / 3(1: c)*') -and ($paneTab.PickNumber -eq 0))
    $vm.TogglePanePick($tabA)
    Check 'pick: from a folder, the next tab is number 2' ($tabA.PickNumber -eq 2)
    $vm.CancelPanePick()
    Check 'pick: cancel clears the numbers' ((-not $vm.IsPickingPanes) -and ($tabA.PickNumber -eq 0) -and ($vm.PanePickText -eq ''))
    $vm.StartPanePick($tabB.Path, $tabB)
    Check 'pick: from a tab, that tab is number 1' ($tabB.PickNumber -eq 1)
    $vm.CancelPanePick()
    # クリック: 中身を表示して選ぶ。選んだタブを見直すだけでは外れない
    $vm.SelectedTab = $tabA
    $vm.StartPanePick(); $vm.ClickPickTab($tabB)
    Check 'pick: clicking a tab shows it and picks it' (($vm.SelectedTab -eq $tabB) -and ($tabB.PickNumber -eq 1))
    $vm.ClickPickTab($tabC); $vm.ClickPickTab($tabB)
    Check 'pick: going back to a picked tab shows it and keeps its number' (($vm.SelectedTab -eq $tabB) -and ($tabB.PickNumber -eq 1) -and ($tabC.PickNumber -eq 2))
    $vm.ClickPickTab($tabB)
    Check 'pick: clicking the shown picked tab again unpicks it' (($vm.SelectedTab -eq $tabB) -and ($tabB.PickNumber -eq 0) -and ($tabC.PickNumber -eq 1))
    $vm.ClickPickTab($tabA); $vm.ClickPickTab($tabB); $vm.ClickPickTab($fourth)
    Check 'pick: a fourth tab is shown but not picked' (($vm.SelectedTab -eq $fourth) -and ($fourth.PickNumber -eq 0))
    $vm.ClickPickTab($paneTab)
    Check 'pick: clicking a pane tab does nothing' ($vm.SelectedTab -eq $fourth)
    $vm.ClickPickTab($tabC); $tabC.NavigateTo("$d\a")
    Check "pick: moving inside a picked tab updates the guide text ($($vm.PanePickText))" ($vm.PanePickText -like '*1: a、*')
    $tabC.NavigateTo("$d\c")
    $vm.CancelPanePick()
    [void]$vm.DeleteGroup($pickGroup)

    # ── ペインの参照元のグループと色
    $GT = $asm.GetType('KT_Explorer.ViewModels.TabGroupViewModel')
    $ga = $vm.Groups[0]; $vm.SetGroupColor($ga, '#30A46C')
    $vm.AddGroup('GB'); $gb = $vm.SelectedGroup; $vm.SetGroupColor($gb, '#1B9BD6')
    function Rgb($brush) { if ($null -eq $brush) { 'null' } else { $c = $brush.Color; '{0},{1},{2},{3}' -f $c.A, $c.R, $c.G, $c.B } }
    $two = [System.Collections.Generic.List[string]]::new(); $two.Add("$d\a"); $two.Add("$d\b")
    Check 'folder spec (no sources): no source, uses the current group color' (($vm.CreatePanes($two)) -and (-not $vm.SelectedTab.Panes[0].HasSource) -and ($null -eq $vm.SelectedTab.Panes[0].SourceViewBackground))
    $src = [System.Array]::CreateInstance($GT, 2); $src[0] = $ga; $src[1] = $gb
    Check 'from existing tabs: each pane keeps its source group' (($vm.CreatePanes($two, $src)) -and ($vm.SelectedTab.Panes[0].SourceGroup -eq $ga) -and ($vm.SelectedTab.Panes[1].SourceGroup -eq $gb))
    $pt = $vm.SelectedTab; $p0 = $pt.Panes[0]; $p1 = $pt.Panes[1]
    Check 'source color: list background 6%, header 24% of each source group' (((Rgb $p0.SourceViewBackground) -eq '255,243,250,246') -and ((Rgb $p0.SourceViewHeaderBackground) -eq '255,205,233,220') -and ((Rgb $p1.SourceViewBackground) -eq '255,241,249,253'))
    Check 'source tag: name and header bar color' (($p0.SourceName -eq $ga.Name) -and ($p1.SourceName -eq 'GB') -and ((Rgb $p0.PaneBarBrush) -eq '255,205,233,220'))
    $vm.SetGroupColor($ga, '#E5B800')
    Check 'changing the source group color updates the pane; a bright tag gets dark text' (((Rgb $p0.SourceViewBackground) -eq '255,253,251,240') -and ($p0.SourceTagTextBrush -eq [System.Windows.Media.Brushes]::Black))
    $vm.SetGroupColor($ga, $null)
    Check 'a source group without a color: white list, transparent header' (((Rgb $p0.SourceViewBackground) -eq '255,255,255,255') -and ($p0.SourceViewHeaderBackground.Color.A -eq 0))
    $gb.Name = 'GB2'
    Check 'renaming the source group updates the tag' ($p1.SourceName -eq 'GB2')
    $vm.DuplicateTab($pt)
    Check 'duplicating a pane tab keeps the sources' (($vm.SelectedTab.Panes[0].SourceGroup -eq $ga) -and ($vm.SelectedTab.Panes[1].SourceGroup -eq $gb))
    $p1.NavigateTo("$d\c")
    Check 'moving inside a pane keeps its source' ($p1.SourceGroup -eq $gb)
    # 2ペインのボタン: 今のグループが参照元
    $vm.SelectedGroup = $gb
    $vm.OpenInNewTab("$d\a")
    $vm.OpenPanesCommand.Execute('2')
    Check '2-pane button: both panes take the current group as the source' (($vm.SelectedTab.Panes[0].SourceGroup -eq $gb) -and ($vm.SelectedTab.Panes[1].SourceGroup -eq $gb))
    # グループを削除すると、そのグループを参照していたペインは参照元なしに戻る
    $vm.SelectedGroup = $ga
    [void]$vm.CreatePanes($two, $src); $keep = $vm.SelectedTab
    $vm.SelectedGroup = $gb; $vm.DeleteGroup($gb) | Out-Null
    Check 'deleting a source group: its panes fall back to no source, others keep theirs' (($null -eq $keep.Panes[1].SourceGroup) -and ($keep.Panes[0].SourceGroup -eq $ga))
}
finally {
    Remove-TestDir $d
}
Show-Result
