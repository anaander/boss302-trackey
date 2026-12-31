$ErrorActionPreference='Stop';$d="$PSScriptRoot";$ci=[Globalization.CultureInfo]::InvariantCulture
function Get-F($r,$p){[BitConverter]::ToSingle([byte[]]($r[$p+3],$r[$p+2],$r[$p+1],$r[$p]),0)}
function Test-Map($map,$vbf,$dataStart,$jsonl){ $raw=[IO.File]::ReadAllBytes($vbf);$o=$dataStart+8+0x16FFF8+2+8;$rec=@{}
 Get-Content -Encoding utf8 $jsonl|%{$_|ConvertFrom-Json}|?{$_.grid}|%{$rec[[regex]::Match($_.title,'\] (\d+) -').Groups[1].Value+'|'+$_.path]=$_}
 $cells=0;$fail=@();$pl=@($map|?{$_.Address})
 foreach($r in $pl){$g=$rec["$($r.HPT_ID)|$($r.Category)"].grid;$a=[Convert]::ToInt32($r.Address,16)-0x180000+$o;$k=[double]::Parse($r.DisplayFactor,$ci);$n=0;$bad=0
  for($i=1;$i -lt $g.rows;$i++){for($j=1;$j -lt $g.cols;$j++){$s=$g.cells[$i][$j]-replace ',','';$q=$s.IndexOf('.');$h=if($q -lt 0){0.5}else{0.5*[Math]::Pow(10,-($s.Length-$q-1))};$x=[double]::Parse($s,$ci)
   $f=if($r.Layout -match 'uint8'){[double]$raw[$a+$n]}elseif($r.Layout -match 'axis,value'){Get-F $raw ($a+8*$n+4)}elseif($r.Layout -match 'value,axis'){Get-F $raw ($a+8*$n)}else{Get-F $raw ($a+4*$n)}
   if(!([Math]::Abs($f*$k-$x) -le $h*1.03+[Math]::Abs($x)*2e-5)){$bad++};$n++;$cells++}}
  if($bad){$fail+="$($r.Name) ($bad)"}}
 "$($pl.Count) placed tables, $cells cells, $($fail.Count) failed";$fail|%{"  FAIL $_"} }
