# ツリーが実際のフォルダに追従することのロジックの検証(画面は出さず、ビルドした DLL を直接呼ぶ)。
# 展開し直し / F5 / 移動先がツリーに無いとき / 表示中のフォルダの変更 / 隠しフォルダへの道筋。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\logic_tree.ps1'
# 操作するフォルダは %TEMP%\kt_test_logic_tree の中だけ。ツリーの根も、このフォルダだけにする(このプロセスの中だけ)。
. (Join-Path $PSScriptRoot 'common.ps1')

if (-not (Test-Path -LiteralPath $global:Kt.Dll)) {
    Write-Output "ABORT: build not found: $($global:Kt.Dll)"
    exit 2
}
Add-Type -AssemblyName PresentationFramework, WindowsBase, PresentationCore
$asm = [Reflection.Assembly]::LoadFrom($global:Kt.Dll)
$MVM = $asm.GetType('KT_Explorer.ViewModels.MainViewModel')
$AS  = $asm.GetType('KT_Explorer.Services.AppState')

# 一覧の読み込み(非同期)とフォルダの監視の通知は、ディスパッチャを回さないと進まない
[System.Threading.SynchronizationContext]::SetSynchronizationContext([System.Windows.Threading.DispatcherSynchronizationContext]::new())
function Pump { [System.Windows.Threading.Dispatcher]::CurrentDispatcher.Invoke([Action]{}, [System.Windows.Threading.DispatcherPriority]::ApplicationIdle) }

$d = New-TestDir 'kt_test_logic_tree'
$savedRoot = $env:KT_EXPLORER_TREE_ROOT
try {
    New-Item -ItemType Directory "$d\parent\old", "$d\other" | Out-Null
    $env:KT_EXPLORER_TREE_ROOT = $d
    $vm = [Activator]::CreateInstance($MVM, [object[]]@([Activator]::CreateInstance($AS)))
    $root = $vm.TreeRoots[0]
    function Child($node, [string]$name) { $node.Children | Where-Object { $_.Name -eq $name } | Select-Object -First 1 }
    function Names($node) { ($node.Children | ForEach-Object { $_.Name }) -join ',' }

    $vm.OpenInNewTab("$d\other")
    $root.IsExpanded = $true
    $parent = Child $root 'parent'
    $parent.IsExpanded = $true
    $old = Child $parent 'old'
    $old.IsExpanded = $true

    # ── 1) 閉じて開き直すと、外で作ったフォルダが出る。残っている子は、そのまま(展開も保つ)
    New-Item -ItemType Directory "$d\parent\added1" | Out-Null
    $parent.IsExpanded = $false; $parent.IsExpanded = $true
    Check "1) collapse and expand shows a folder created outside ($(Names $parent))" ([bool](Child $parent 'added1'))
    Check '1) an existing child is kept (same node, still expanded)' ([object]::ReferenceEquals((Child $parent 'old'), $old) -and $old.IsExpanded)

    # ── 2) F5 で、開いている部分のツリーも更新する
    New-Item -ItemType Directory "$d\parent\added2" | Out-Null
    $vm.RefreshCommand.Execute($null)
    Check "2) F5 updates the tree ($(Names $parent))" ([bool](Child $parent 'added2'))

    # ── 3) 移動先がツリーに無ければ、読み直して選ぶ
    New-Item -ItemType Directory "$d\parent\added3" | Out-Null
    $vm.CurrentFolder.NavigateTo("$d\parent\added3")
    Check "3) moving to a folder the tree does not have yet selects it (selected: $($vm.LastSyncedTreeNode.Name))" ($vm.LastSyncedTreeNode.FullPath -eq "$d\parent\added3")

    # ── 4) 表示中のフォルダの中が変わったら(作成・名前の変更・削除)、ツリーも変わる
    $vm.CurrentFolder.NavigateTo("$d\parent")
    New-Item -ItemType Directory "$d\parent\live" | Out-Null
    [void](Wait-Until { Pump; [bool](Child $parent 'live') } 5000 100)
    Check "4) a folder created in the shown folder appears by itself ($(Names $parent))" ([bool](Child $parent 'live'))
    Rename-Item -LiteralPath "$d\parent\live" -NewName 'live2'
    [void](Wait-Until { Pump; [bool](Child $parent 'live2') -and -not (Child $parent 'live') } 5000 100)
    Check "4) a rename follows ($(Names $parent))" ([bool](Child $parent 'live2') -and -not (Child $parent 'live'))
    Remove-Item -LiteralPath "$d\parent\live2" -Recurse -Force -Confirm:$false
    [void](Wait-Until { Pump; -not (Child $parent 'live2') } 5000 100)
    Check "4) a delete follows ($(Names $parent))" (-not (Child $parent 'live2'))

    # ── 5) 隠しフォルダの中にいる間だけ、そこまでの道筋を出す
    New-Item -ItemType Directory "$d\parent\secret\inner", "$d\parent\secret2" | Out-Null
    foreach ($h in "$d\parent\secret", "$d\parent\secret2") { (Get-Item -LiteralPath $h -Force).Attributes = 'Directory, Hidden' }
    $vm.CurrentFolder.NavigateTo("$d\parent\secret\inner")
    Check "5) a folder inside a hidden folder is selected (selected: $($vm.LastSyncedTreeNode.Name))" ($vm.LastSyncedTreeNode.FullPath -eq "$d\parent\secret\inner")
    Check "5) other hidden folders stay hidden ($(Names $parent))" ([bool](Child $parent 'secret') -and -not (Child $parent 'secret2'))
    $vm.CurrentFolder.NavigateTo("$d\other")
    Check "5) after leaving, the hidden folder is gone again ($(Names $parent))" (-not (Child $parent 'secret'))
    Check '5) the tree follows to the new place' ($vm.LastSyncedTreeNode.FullPath -eq "$d\other")
    Check '5) the list was not moved by the tree update' ($vm.CurrentFolder.Path -eq "$d\other")
}
finally {
    $env:KT_EXPLORER_TREE_ROOT = $savedRoot
    foreach ($h in "$d\parent\secret", "$d\parent\secret2") { if (Test-Path -LiteralPath $h) { (Get-Item -LiteralPath $h -Force).Attributes = 'Directory' } }
    Remove-TestDir $d
}
Show-Result
