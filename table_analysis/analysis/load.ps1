$ErrorActionPreference='Stop'
$d="$PSScriptRoot"
$body=(Get-Content -Raw "$d\scrape.cs") -replace '(?m)^using .*$',''
Add-Type -TypeDefinition ("using System.Linq;using System.Windows.Automation;using System.Threading;using System.Diagnostics;`n"+(Get-Content -Raw "$d\nav.cs")+$body) -ReferencedAssemblies System.Drawing,Accessibility,System.Core,UIAutomationClient,UIAutomationTypes,WindowsBase
[void][N]::SetProcessDPIAware()
$m=(Get-Process 'VCM Editor').MainWindowHandle; $t=[N]::Tree($m)
$items=Get-Content -Encoding utf8 "$d\tree.tsv"
