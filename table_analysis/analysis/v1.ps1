. "$PSScriptRoot\vlib.ps1"
$new=Import-Csv "$d\tk_map_v2.csv";$old=@{};Import-Csv "$PSScriptRoot\..\Boss302_table_map.csv"|%{$old["$($_.HPT_ID)|$($_.Category)"]=$_}
$bk="$d\Boss302_table_map_v1.csv";if(!(Test-Path $bk)){Copy-Item "$PSScriptRoot\..\Boss302_table_map.csv" $bk}
$out=foreach($r in $new){if($r.Name -match '^(Spark Borderline Correction ECT Multiplier|VCT Intake Cam Phasing Limit vs\. RPM|Idle Airflow Mult \(P/N\) vs\. ECT vs\. ERT)$'){$old["$($r.HPT_ID)|$($r.Category)"]}else{$r}}
"TRACK KEY MAP: "+((Test-Map $out "$PSScriptRoot\..\..\trackey\DR3A-SEMABM-5BA.VBF" 0x26A "$d\params.jsonl") -join "`n")
$out|Export-Csv -NoTypeInformation -Encoding UTF8 "$PSScriptRoot\..\Boss302_table_map.csv"
$out|group Confidence|%{"  $($_.Count) $($_.Name)"}
