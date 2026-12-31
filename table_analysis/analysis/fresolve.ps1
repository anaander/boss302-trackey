$ErrorActionPreference='Stop'; $d="$PSScriptRoot"; $ci=[Globalization.CultureInfo]::InvariantCulture
Add-Type -TypeDefinition (Get-Content -Raw "$d\match.cs") -ReferencedAssemblies System.Core
[M]::Hi=0x1B5000; [M]::Init("$d\factory\image.bin")
function Read-Num($s){ $x=0.0; if([double]::TryParse(($s -replace ',',''),'Float',$ci,[ref]$x)){$x}else{$null} }
function Get-Half($s){ $q=$s -replace ',',''; $i=$q.IndexOf('.'); if($i -lt 0){0.5}else{0.5*[Math]::Pow(10,-($q.Length-$i-1))} }
$frec=@(Get-Content -Encoding utf8 "$d\params_factory.jsonl"|%{$_|ConvertFrom-Json}); $arec=@(Get-Content -Encoding utf8 "$d\params.jsonl"|%{$_|ConvertFrom-Json})
$fg=@{};$frec|?{$_.grid}|%{$fg["$($_.node)"]=$_}
$tab=@(); foreach($r in (Get-ChildItem "$d\fm_*.csv"|%{Import-Csv $_.FullName})){ $g=$fg[$r.node].grid
 $v=New-Object Collections.Generic.List[double];$h=New-Object Collections.Generic.List[double]; for($i=1;$i -lt $g.rows;$i++){for($j=1;$j -lt $g.cols;$j++){$x=Read-Num $g.cells[$i][$j];if($null -eq $x){$x=0};$v.Add($x);$h.Add((Get-Half ([string]$g.cells[$i][$j])))}}
 $st=if($r.type -match '^f32/8'){8}elseif($r.type -match '^s8/1/\S+ u8'){1}else{4}; $cand=@(($r.addr -split ' ')|?{$_}|%{[Convert]::ToInt32($_,16)}); $k=1.0
 if($cand.Count -and $st -ne 1 -and -not [M]::Check($cand[0],$v.ToArray(),$h.ToArray(),$st,1)){$k=$null;foreach($q in 0.7375621,1.3558179,2.2046226,0.1450377,0.45359237){if([M]::Check($cand[0],$v.ToArray(),$h.ToArray(),$st,$q)){$k=$q;break}}}
 $idx=$null;$fam=$null;$nm=$r.name -replace '\s+vs\.?.*$',''
 if($nm -match 'Mapped Point (\d+)$'){$idx=[int]$Matches[1];$fam=$nm -replace '\d+$','#'}elseif($nm -match '^MAP .*Optimum Power$'){$idx=15;$fam=$nm -replace 'Optimum Power$','Mapped Point #'}elseif($r.name -match '(\d+)(st|nd|rd|th) Firing'){$idx=[int]$Matches[1];$fam=$r.name -replace '\d+(st|nd|rd|th) Firing','# Firing'}elseif($r.name -match 'Cyl (\d+)\b'){$idx=[int]$Matches[1];$fam=$r.name -replace 'Cyl \d+','Cyl #'}
 $o=[pscustomobject]@{r=$r;v=$v.ToArray();h=$h.ToArray();st=$st;k=$k;cand=$cand;idx=$idx;fam=$fam;addr=$null;conf='';why=''}
 if($null -eq $k){$o.k=1.0;$o.cand=@();$o.why='nonstandard scale';"nonstandard scale: $($r.name) k=$($r.ks)"}
 elseif($cand.Count -eq 1){$o.addr=$cand[0];$o.conf=if([int]$r.distinct -ge 4 -or $r.axis -eq 'paired'){'Confirmed'}else{'Probable'};$o.why='only location matching all cells'}
 $tab+=$o }
foreach($f in $tab|?{$_.fam}|group {"$($_.fam)|$($_.v.Length)|$($_.st)"}){ $ms=$f.Group;if($ms.Count -lt 3){continue};$step=$ms[0].v.Length*$ms[0].st;$vote=@{}
 foreach($q in $ms|?{$_.cand.Count -and $_.cand.Count -le 8 -and [int]$_.r.distinct -ge 2}){foreach($a in $q.cand){$vote[$a-$q.idx*$step]++}}; if(!$vote.Count){continue}
 $mx=($vote.Values|measure -Max).Maximum;$bs=@($vote.Keys|?{$vote[$_] -eq $mx});"family $($f.Name) n=$($ms.Count) votes=$mx bases=$(($bs|%{$_.ToString('X6')}) -join ',')"
 if($mx -ge 3 -and $bs.Count -eq 1){foreach($q in $ms|?{$null -eq $_.addr}){$a=$bs[0]+$q.idx*$step;if([M]::Check($a,$q.v,$q.h,$q.st,$q.k)){$q.addr=$a;$q.conf='Inferred';$q.why="fixed 0x$($step.ToString('X')) spacing, $mx members agree"}}} }
# cross-check with Track Key map (array-start addresses)
$amap=Import-Csv "$PSScriptRoot\..\Boss302_table_map.csv"; $aid=@{};$amap|?{$_.HPT_ID}|%{$aid[$_.HPT_ID]=$_}; $m2=@{}; Import-Csv "$d\match2.csv"|?{$_.id}|%{$m2[$_.id]=$_}
$fs={param($q)if($q.st -eq 8 -and $q.r.name -ne 'LTFT Air Mass vs. Cell'){$q.addr-4}else{$q.addr}}
$anc=@($tab|?{$_.conf -eq 'Confirmed' -and $aid[$_.r.id] -and $aid[$_.r.id].Confidence -eq 'Confirmed'}|%{[pscustomobject]@{f=(&$fs $_);a=[Convert]::ToInt32($aid[$_.r.id].Address,16);n=$_.r.name}}|sort f)
$inv=@();for($i=1;$i -lt $anc.Count;$i++){if($anc[$i].a -le $anc[$i-1].a -and $anc[$i].f -ne $anc[$i-1].f){$inv+="$($anc[$i-1].n) -> $($anc[$i].n)"}}
"anchors confirmed in both: $($anc.Count); adjacent order breaks: $($inv.Count)";$inv|select -First 10|%{"  $_"}
# order test for A-inferred stock tables: position must fall between surrounding anchors
$okk=0;$no=@();foreach($q in $tab|?{$null -ne $_.addr}){ $z=$aid[$q.r.id];if(!$z -or $z.Confidence -ne 'Inferred'){continue};$x=&$fs $q;$ya=[Convert]::ToInt32($z.Address,16);$p=$anc|?{$_.f -lt $x}|select -Last 1;$nx=$anc|?{$_.f -gt $x}|select -First 1; if((!$p -or $p.a -lt $ya) -and (!$nx -or $nx.a -gt $ya)){$okk++}else{$no+=$q.r.name} }
"inferred stock entries consistent with cross-file order: $okk; inconsistent $($no.Count)";$no|select -First 12|%{"  $_"}
# gap transfer
$all=@($tab|?{$null -ne $_.addr -and $aid[$_.r.id] -and $aid[$_.r.id].Address}|%{[pscustomobject]@{f=(&$fs $_);a=[Convert]::ToInt32($aid[$_.r.id].Address,16);n=$_.r.name}}|sort f)
$near={param($val,$side) $all|sort {[Math]::Abs($_.$side-$val)}|select -First 6}
$tf=@();foreach($q in $tab|?{$null -eq $_.addr -and $_.cand.Count -gt 1}){ $z=$aid[$q.r.id];if(!$z -or !$z.Address){continue};$ya=[Convert]::ToInt32($z.Address,16);$of=if($q.st -eq 8){4}else{0};$good=@($q.cand|?{$c=$_-$of;@(&$near $c 'f'|?{[Math]::Abs($_.f-$c) -le 0x1000 -and ($_.f-$c) -eq ($_.a-$ya)}).Count -ge 1}); if($good.Count -eq 1){$q.addr=$good[0];$q.conf='Inferred';$q.why='same spacing to neighbours as in Track Key file';$tf+=$q.r.name} }
"factory entries resolved from Track Key spacing: $($tf.Count)"; $tf|%{"  $_"}
$ta=@();foreach($z in $amap|?{!$_.Address -and $_.HPT_ID -and $_.Name -notmatch 'Track Key'}){ $q=$tab|?{$_.r.id -eq $z.HPT_ID -and $null -ne $_.addr}|select -First 1;$w=$m2[$z.HPT_ID];if(!$q -or !$w -or !$w.addr){continue};$x=&$fs $q;$of=if($q.st -eq 8){4}else{0}
 $good=@(($w.addr -split ' '|select -Unique)|%{[Convert]::ToInt32($_,16)-$of}|?{$c=$_;@(&$near $c 'a'|?{[Math]::Abs($_.a-$c) -le 0x1000 -and ($_.a-$c) -eq ($_.f-$x)}).Count -ge 1}); if($good.Count -eq 1){$z.Confidence='Inferred';$z.Address='0x'+$good[0].ToString('X6');$z.OtherCandidates='';$z.Basis='same spacing to neighbours as in factory file';$ta+="$($z.Name) $($z.Address)"} }
"Track Key map entries newly resolved from factory spacing: $($ta.Count)"; $ta|%{"  $_"}
$amap|Export-Csv -NoTypeInformation -Encoding UTF8 "$d\tk_map_v2.csv"
foreach($q in $tab|?{$null -eq $_.addr}){ if($q.cand.Count -gt 1 -and [int]$q.r.n -le 8){$q.conf='Ambiguous';$q.why='several identical locations'}elseif([int]$q.r.n -gt 8){$q.conf='Unresolved';$q.why='flat or low-variety table matches many places'}else{$q.conf='Not found';if(!$q.why){$q.why='no match'}} }
$rows=$tab|%{ $s=if($null -ne $_.addr){'0x'+(&$fs $_).ToString('X6')}else{''};$q=$_;$z=$aid[$q.r.id];[pscustomobject][ordered]@{Confidence=$q.conf;Address=$s;HPT_ID=$q.r.id;Name=$q.r.name;Category=$q.r.path;Rows=$q.r.rows;Cols=$q.r.cols;Layout=if($q.st -eq 1){'uint8 array'}elseif($q.r.name -eq 'LTFT Air Mass vs. Cell'){'float32 BE (value,axis) pairs'}elseif($q.st -eq 8){'float32 BE (axis,value) pairs'}else{'float32 BE array'};DisplayFactor=$q.k.ToString('G6',$ci);TrackKeyFileAddress=if($z){$z.Address}else{''};OtherCandidates=if($q.conf -eq 'Ambiguous'){($q.cand|%{'0x'+$(if($q.st -eq 8){$_-4}else{$_}).ToString('X6')}) -join ' '}else{''};Basis=$q.why} }
$rows|sort @{e={if($_.Address){0}else{1}}},Address|Export-Csv -NoTypeInformation -Encoding UTF8 "$PSScriptRoot\..\Boss302_factory_table_map.csv"
"FACTORY RESULT:";$rows|group Confidence|%{"  $($_.Count) $($_.Name)"}
"not found detail:";$tab|?{$_.conf -eq 'Not found'}|%{"  $($_.r.name) d=$($_.r.distinct) vals=$(($_.v|select -First 12) -join ',')"}
# value differences between calibrations
$ab=@{};$arec|%{$ab[$_.path]=$_};$df=@();$cmpT=0;$cmpS=0
$val={param($r)$e=@($r.ctl|?{$_ -like 'EDIT|*' -and $_ -ne 'EDIT|[Text Filter]' -and $_ -notmatch '^EDIT\|(\[ECM\].*)?$'});$c=@($r.ctl|?{$_ -like 'COMBOBOX|*'});if($e.Count){$e[0].Substring(5)}elseif($c.Count){$c[0].Substring(9)}else{''}}
foreach($r in $frec){$o=$ab[$r.path];if(!$o){continue}
 if($r.grid -and $o.grid){$cmpT++;$x=($r.grid.cells|%{$_ -join ','}) -join ';';$y=($o.grid.cells|%{$_ -join ','}) -join ';';if($x -ne $y){$nc=0;if($r.grid.rows -eq $o.grid.rows -and $r.grid.cols -eq $o.grid.cols){for($i=1;$i -lt $r.grid.rows;$i++){for($j=1;$j -lt $r.grid.cols;$j++){if($r.grid.cells[$i][$j] -ne $o.grid.cells[$i][$j]){$nc++}}}}else{$nc=-1};$df+=[pscustomobject]@{Kind='table';Name=$r.name;Category=$r.path;OpenFile="$nc cells differ";TrackKeyFile=''}}}
 elseif(!$r.grid -and !$o.grid){$cmpS++;$x=&$val $r;$y=&$val $o;if($x -ne $y){$df+=[pscustomobject]@{Kind='scalar';Name=$r.name;Category=$r.path;OpenFile=$x;TrackKeyFile=$y}}} }
$df|Export-Csv -NoTypeInformation -Encoding UTF8 "$PSScriptRoot\..\Boss302_calibration_differences.csv"
"compared $cmpT tables, $cmpS scalars; differing: $(@($df|?{$_.Kind -eq 'table'}).Count) tables, $(@($df|?{$_.Kind -eq 'scalar'}).Count) scalars"; $df|select -First 45|%{"  $($_.Kind): $($_.Name) | $($_.OpenFile) | $($_.TrackKeyFile)"}
