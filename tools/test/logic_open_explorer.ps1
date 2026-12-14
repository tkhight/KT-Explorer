# 「エクスプローラーで開く」のロジックの検証(エクスプローラーは起動しない)。
# 起動の引数の組み立てと、自分で開いた窓を取り込まないための記憶。
# 事前に: dotnet build src/KT_Explorer/KT_Explorer.csproj -o "$TEMP/kt_build_check"
# 使い方: & 'E:\KT_Applications\KT_Explorer\tools\test\logic_open_explorer.ps1'
. (Join-Path $PSScriptRoot 'common.ps1')

if (-not (Test-Path -LiteralPath $global:Kt.Dll)) {
    Write-Output "ABORT: build not found: $($global:Kt.Dll)"
    exit 2
}
Add-Type -AssemblyName PresentationFramework, WindowsBase, PresentationCore
$asm = [Reflection.Assembly]::LoadFrom($global:Kt.Dll)
$FA = $asm.GetType('KT_Explorer.Services.FolderActions')
$ECS = $asm.GetType('KT_Explorer.Services.ExplorerCaptureService')
$flags = [Reflection.BindingFlags]'Static, NonPublic'
function StartInfo([string]$path, [bool]$folder) { $FA.GetMethod('ExplorerStartInfo', $flags).Invoke($null, [object[]]@($path, $folder)) }
function Ignore([string]$folder) { [void]$ECS.GetMethod('Ignore', $flags).Invoke($null, [object[]]@($folder)) }
function Take([string]$folder) { $ECS.GetMethod('TakeIgnored', $flags).Invoke($null, [object[]]@($folder)) }

$i = StartInfo 'C:\a b,c' $true
Check 'folder: explorer.exe with the quoted path' ($i.FileName -eq 'explorer.exe' -and $i.Arguments -eq '"C:\a b,c"')
$i = StartInfo 'C:\a\x, y.txt' $false
Check 'file: /select with the quoted path' ($i.Arguments -eq '/select,"C:\a\x, y.txt"')

Check 'not ignored by default' (-not (Take 'C:\kt\one'))
Ignore 'C:\kt\one\'
Check 'another folder is still captured' (-not (Take 'C:\kt\two'))
Check 'the folder opened here is ignored (case and trailing \ do not matter)' (Take 'c:\KT\One')
Check 'only once: the next window of the same folder is captured' (-not (Take 'C:\kt\one'))
Ignore 'C:\kt\one'; Ignore 'C:\kt\one'
Check 'opened twice -> two windows are ignored' ((Take 'C:\kt\one') -and (Take 'C:\kt\one') -and -not (Take 'C:\kt\one'))

# 期限の切れた記憶は使わない
$list = $ECS.GetField('_ignored', $flags).GetValue($null)
$list.Add([ValueTuple[string, datetime]]::new('C:\kt\old', [DateTime]::UtcNow.AddSeconds(-1)))
Check 'an expired entry is not used' (-not (Take 'C:\kt\old'))

Show-Result
