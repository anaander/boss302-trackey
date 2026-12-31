. "$PSScriptRoot\vlib.ps1"
$A=[IO.File]::ReadAllBytes("$d\image.bin");$B=[IO.File]::ReadAllBytes("$d\factory\image.bin")
$aS=[Text.Encoding]::GetEncoding(28591).GetString($A,0x180000,0x45000);$bS=[Text.Encoding]::GetEncoding(28591).GetString($B,0x180000,0x35000)
function Find-B($s,[byte[]]$p){$q=[Text.Encoding]::GetEncoding(28591).GetString($p);$o=@();$i=-1;while(($i=$s.IndexOf($q,$i+1,[StringComparison]::Ordinal)) -ge 0 -and $o.Count -lt 12){$o+='0x'+(0x180000+$i).ToString('X6')};$o -join ' '}
"BYTES: emission[0,10,11,11,11] factory: $(Find-B $bS (0,10,11,11,11)) | TKfile: $(Find-B $aS (0,10,11,11,11))"
"BYTES: stability[0,7,0,0,0,0,0] factory: $(Find-B $bS (0,7,0,0,0,0,0)) | TKfile: $(Find-B $aS (0,7,0,0,0,0,0))"
$one=0x44,0x93,0x80,0
"IMEP single 1180.0 floats, factory: $(Find-B $bS $one) | TKfile: $(Find-B $aS $one)"
foreach($f in 'params_factory','params'){Get-Content -Encoding utf8 "$d\$f.jsonl"|?{$_ -match '"name":"(Torque Max IMEP|VCT Optimal Stability Mapped|VCT Emission Reduction Mapped)'}|%{$j=$_|ConvertFrom-Json;"$f $($j.title) : "+(($j.grid.cells|%{$_ -join '='}) -join ' ')}}
Import-Csv "$d\Boss302_table_map_v1.csv"|?{$_.Name -match 'IMEP'}|%{"map1: $($_.Name) $($_.Confidence) $($_.Address) $($_.Layout) $($_.Basis)"; if($_.Address){$y=[Convert]::ToInt32($_.Address,16);"  TKfile: "+((-16..24|%{(Get-F $A ($y+4*$_)).ToString('G5')}) -join ' ')}}
Get-ChildItem "$d\fm_*.csv"|%{Import-Csv $_.FullName}|?{$_.name -match 'IMEP'}|%{"fm: $($_.name) n=$($_.n) $($_.addr)"}
"HASH hptA $((Get-FileHash "$env:HPT_TRACKEY").Hash.Substring(0,8)) vbfA $((Get-FileHash "$PSScriptRoot\..\..\trackey\DR3A-SEMABM-5BA.VBF").Hash.Substring(0,8)) vbfB $((Get-FileHash "$PSScriptRoot\..\..\stock\DR3A-14C204-ZC.VBF").Hash.Substring(0,8)); openfile modified $((Get-Item "$env:HPT_FACTORY").LastWriteTime)"
