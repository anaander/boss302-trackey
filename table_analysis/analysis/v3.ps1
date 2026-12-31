. "$PSScriptRoot\vlib.ps1"
$A=[IO.File]::ReadAllBytes("$d\image.bin");$B=[IO.File]::ReadAllBytes("$d\factory\image.bin");$fm=Import-Csv "$PSScriptRoot\..\Boss302_factory_table_map.csv";$ak=@{};Import-Csv "$d\Boss302_table_map_v1.csv"|?{$_.HPT_ID}|%{$ak[$_.HPT_ID]=$_}
$res=@();$n=0;foreach($r in $fm|?{$_.Address}){$z=$ak[$r.HPT_ID];if(!$z -or !$z.Address -or $z.Rows -ne $r.Rows -or $z.Cols -ne $r.Cols -or $z.Layout -ne $r.Layout){continue};$n++;$len=[int]$r.Rows*[int]$r.Cols*$(if($r.Layout -match 'pairs'){8}elseif($r.Layout -match 'uint8'){1}else{4});$x=[Convert]::ToInt32($r.Address,16);$y=[Convert]::ToInt32($z.Address,16);$c=0;$mx=0.0
 if($r.Layout -match 'uint8'){for($i=0;$i -lt $len;$i++){if($A[$y+$i] -ne $B[$x+$i]){$c++}}}else{for($i=0;$i -lt $len;$i+=4){$p=Get-F $B ($x+$i);$q=Get-F $A ($y+$i);if($p -ne $q){$c++;$e=[Math]::Abs($q-$p);if($e -gt $mx){$mx=$e}}}}
 if($c){$res+=[pscustomobject]@{Name=$r.Name;HPT_ID=$r.HPT_ID;FactoryAddress=$r.Address;TrackKeyFileAddress=$z.Address;ValuesDiffering=$c;LargestRawDifference=$mx.ToString('G5',$ci);Category=$r.Category}}}
$res|Export-Csv -NoTypeInformation -Encoding UTF8 "$PSScriptRoot\..\Boss302_calibration_differences.csv"
"BINARY DIFF: $n stock tables compared, $($res.Count) differ";$res|%{"  $($_.Name) n=$($_.ValuesDiffering) max=$($_.LargestRawDifference)"}
