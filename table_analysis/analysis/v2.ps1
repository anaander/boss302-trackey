. "$PSScriptRoot\vlib.ps1"
"FACTORY MAP: "+((Test-Map (Import-Csv "$PSScriptRoot\..\Boss302_factory_table_map.csv") "$PSScriptRoot\..\..\stock\DR3A-14C204-ZC.VBF" 0x399 "$d\params_factory.jsonl") -join "`n")
