$ErrorActionPreference='Stop'; $d="$PSScriptRoot"; $ci=[Globalization.CultureInfo]::InvariantCulture
Add-Type -TypeDefinition (Get-Content -Raw "$d\match.cs") -ReferencedAssemblies System.Core
[M]::Init("$d\image.bin")
function Read-Num($s){ $x=0.0; if([double]::TryParse(($s -replace ',',''),'Float',$ci,[ref]$x)){$x}else{$null} }
function Get-Half($s){ $q=$s -replace ',',''; $i=$q.IndexOf('.'); if($i -lt 0){0.5}else{0.5*[Math]::Pow(10,-($q.Length-$i-1))} }
function Hx($s){[Convert]::ToInt32($s,16)}
$all=Get-Content -Encoding utf8 "$d\params.jsonl" | %{ $_ | ConvertFrom-Json }; $rec=@{}; $all|?{$_.grid}|%{$rec[[int]$_.node]=$_}
$Tab=@()
foreach($r in Import-Csv "$d\match2.csv"){ $g=$rec[[int]$r.node].grid;$v=New-Object Collections.Generic.List[double];$h=New-Object Collections.Generic.List[double]
 for($i=1;$i -lt $g.rows;$i++){for($j=1;$j -lt $g.cols;$j++){$x=Read-Num $g.cells[$i][$j];if($null -eq $x){$x=0};$v.Add($x);$h.Add((Get-Half ([string]$g.cells[$i][$j])))}}
 if($r.name -match '^VCT Optimal Stability Mapped Points'){$r.addr='';$r.n=0}; $st=if($r.axis -eq 'paired' -or $r.type -eq 'f32/8/1d'){8}elseif($r.type -match '^s8/1/(row|1d) u8'){1}else{4}; $k=1.0
 $cand=@(($r.addr -split ' ')|?{$_}|select -Unique|%{Hx $_})
 if($cand.Count -and -not [M]::Check($cand[0],$v.ToArray(),$h.ToArray(),$st,1)){ foreach($q in 0.7375621,1.3558179,2.2046226,0.1450377,0.45359237,([double]::Parse($r.k,$ci))){ if([M]::Check($cand[0],$v.ToArray(),$h.ToArray(),$st,$q)){$k=$q;break} } }
 $tk=$r.name -match 'Track Key'; $base=($r.name -replace '\s*-?\s*Track Key','' -replace '\s+vs\.?.*?(?=\s*\(|$)','' -replace '\s*-\s*',' ' -replace '\s+',' ').Trim()
 $idx=$null;$fam=$null
 if($base -match 'Mapped Point (\d+)$'){$idx=[int]$Matches[1];$fam=$base -replace 'Mapped Point \d+$','MP'}elseif($base -match 'VCT Optimum Power$' -and $base -match '^MAP '){$idx=15;$fam=$base -replace 'Optimum Power$','MP'}elseif($r.name -match 'Cyl (\d+)\b'){$idx=[int]$Matches[1];$fam=($r.name -replace 'Cyl \d+','Cyl #' -replace '\s*-?\s*Track Key','')}elseif($r.name -match '(\d+)(st|nd|rd|th) Firing'){$idx=[int]$Matches[1];$fam=($r.name -replace '\d+(st|nd|rd|th) Firing','# Firing' -replace '\s*-?\s*Track Key','')}
 $Tab+=[pscustomobject]@{r=$r;v=$v.ToArray();h=$h.ToArray();st=$st;k=$k;cand=$cand;tk=$tk;base=$base;idx=$idx;fam=$fam;addr=$null;conf='';why=''} }
# 1 unique
foreach($t in $Tab){ if($t.cand.Count -eq 1 -and $t.r.nonnum -eq '0' -and [int]$t.r.n -le 8){ $t.addr=$t.cand[0]; if([int]$t.r.distinct -ge 4 -or ($t.st -eq 8)){$t.conf='Confirmed'}else{$t.conf='Probable'}; $t.why='only location matching all cells' } }
# control
$ctl=0;$cn=0; foreach($t in $Tab|?{$_.conf -eq 'Confirmed' -and [int]$_.r.distinct -ge 4}){ $rv=[double[]]$t.v.Clone();[Array]::Reverse($rv);$rh=[double[]]$t.h.Clone();[Array]::Reverse($rh); if(($rv -join ',') -ne ($t.v -join ',')){ $cn++; if([M]::Find($rv,$rh,[int]$t.r.rows,[int]$t.r.cols,$true,3,$false).Count){$ctl++} } }
"CONTROL: reversed tables that still matched: $ctl of $cn"
# 2 families
foreach($f in $Tab|?{$_.fam}|group fam){ foreach($sz in $f.Group|group {"$($_.v.Length)/$($_.st)"}){ $mem=$sz.Group; $step=$mem[0].v.Length*$mem[0].st; $vote=@{}
  foreach($side in $false,$true){ $ms=@($mem|?{$_.tk -eq $side}); if($ms.Count -lt 3){continue}; $vote=@{}
   foreach($m in $ms|?{$_.cand.Count -le 8 -and [int]$_.r.distinct -ge 3}){ foreach($a in $m.cand){$vote[$a-$m.idx*$step]++} }
   if(!$vote.Count){continue}; $mx=($vote.Values|measure -Max).Maximum; if($mx -lt 3){continue}; $bs=@($vote.Keys|?{$vote[$_] -eq $mx}|sort)
   $full=@($bs|?{$b=$_;-not ($ms|?{-not [M]::Check($b+$_.idx*$step,$_.v,$_.h,$_.st,$_.k)})}); 
   $pick=$null;$how=''
   if($bs.Count -eq 1){$pick=$bs[0];$how="fixed 0x$($step.ToString('X')) spacing, $mx members agree"}elseif($bs.Count -eq 2){$pick=if($side){$bs[1]}else{$bs[0]};$how="fixed 0x$($step.ToString('X')) spacing + stock-before-Track-Key order"}
   if($null -ne $pick){ foreach($m in $ms|?{$null -eq $_.addr}){ $a=$pick+$m.idx*$step; if([M]::Check($a,$m.v,$m.h,$m.st,$m.k)){$m.addr=$a;$m.conf='Inferred';$m.why=$how} } }
   "family $($f.Name) tk=$side n=$($ms.Count) bases=$(($bs|%{$_.ToString('X6')}) -join ',') votes=$mx resolved=$(@($ms|?{$_.addr}).Count)" } } }
# 3 stock/TK pairs
foreach($p in $Tab|group {"$($_.base)|$($_.v.Length)"}){ $s=@($p.Group|?{!$_.tk});$k2=@($p.Group|?{$_.tk}); if($s.Count -ne 1 -or $k2.Count -ne 1){continue}; $s=$s[0];$k2=$k2[0]
 if($s.addr -or $k2.addr){ foreach($q in @(@($s,$k2),@($k2,$s))){ if($null -eq $q[0].addr -and $q[1].addr -and $q[0].cand.Count -gt 1 -and [int]$q[0].r.n -le 40){ $o=@($q[0].cand|?{if($q[0].tk){$_ -gt $q[1].addr}else{$_ -lt $q[1].addr}}|sort {[Math]::Abs($_-$q[1].addr)}); if($o.Count -and [Math]::Abs($o[0]-$q[1].addr) -eq $q[0].v.Length*$q[0].st){$q[0].addr=$o[0];$q[0].conf='Inferred';$q[0].why='adjacent to its located stock/Track Key twin'} } }; continue }
 if($s.cand.Count -eq 2 -and $k2.cand.Count -eq 2 -and ($s.cand -join ',') -eq ($k2.cand -join ',')){ $s.addr=$s.cand[0];$k2.addr=$k2.cand[1]; foreach($q in $s,$k2){$q.conf='Inferred';$q.why='two identical copies; stock-before-Track-Key order'} } }
foreach($t in $Tab|?{$null -eq $_.addr}){ if($t.cand.Count -gt 1 -and [int]$t.r.n -le 8){$t.conf='Ambiguous';$t.why='several identical locations'}elseif([int]$t.r.n -gt 8){$t.conf='Unresolved';$t.why=if([int]$t.r.distinct -le 2){'flat/near-constant table, matches many places'}else{'many matches'}}else{$t.conf='Not found';$t.why='no match'} }
# conflicts: one address, different names
"conflicts:"; $Tab|?{$_.addr}|group addr|?{$_.Count -gt 1}|%{"  $([int]$_.Name|%{$_.ToString('X6')}) "+(($_.Group|%{"$($_.r.name) [$($_.conf)]"}) -join ' || ')}
$used=New-Object 'bool[]' ((0x1C5000-0x180000)/4)
foreach($t in $Tab){ $as=if($t.addr){@($t.addr)}elseif($t.conf -eq 'Ambiguous'){$t.cand}else{@()}; foreach($a in $as){ $lo=if($t.st -eq 8){$a-4}else{$a}; for($q=$lo;$q -lt $a+$t.v.Length*$t.st-$(if($t.st -eq 8){4}else{0});$q+=4){$used[($q-0x180000)/4]=$true} } }
$rows=foreach($t in $Tab){ $ax=''; if($t.addr -and $t.r.axisaddr){ $ax=(@($t.r.axisaddr -split ' ')|%{ $pp=$_ -split ':'; $c=@($pp[1] -split ','|?{$_ -match '\*(0\.99[5-9]\d*|1(\.00\d*)?|0\.737\d*)$'}|%{Hx ($_ -split '\*')[0]}|sort {[Math]::Abs($_-$t.addr)}); if($c.Count){"$($pp[0])=0x$($c[0].ToString('X6'))"} }) -join ' ' }
 [pscustomobject][ordered]@{Confidence=$t.conf;Address=if($t.addr){'0x'+$(if($t.st -eq 8 -and $t.r.name -ne 'LTFT Air Mass vs. Cell'){$t.addr-4}else{$t.addr}).ToString('X6')}else{''};HPT_ID=$t.r.id;Name=$t.r.name;Category=$t.r.path;Rows=$t.r.rows;Cols=$t.r.cols;Layout=if($t.st -eq 1){'uint8 array'}elseif($t.r.name -eq 'LTFT Air Mass vs. Cell'){'float32 BE (value,axis) pairs'}elseif($t.st -eq 8){'float32 BE (axis,value) pairs'}else{'float32 BE array'};DisplayFactor=$t.k.ToString('G6',$ci);NearestAxes=$ax;OtherCandidates=if($t.addr){''}elseif($t.conf -eq 'Ambiguous'){($t.cand|%{'0x'+$(if($t.st -eq 8){$_-4}else{$_}).ToString('X6')}) -join ' '}else{''};Basis=$t.why} }
$rows|sort @{e={if($_.Address){0}else{1}}},Address|Export-Csv -NoTypeInformation -Encoding UTF8 "$PSScriptRoot\..\Boss302_table_map.csv"
$sc=foreach($s in $all|?{!$_.grid}){ $e=@($s.ctl|?{$_ -like 'EDIT|*' -and $_ -ne 'EDIT|[Text Filter]' -and $_ -ne 'EDIT|'}); $cb=@($s.ctl|?{$_ -like 'COMBOBOX|*'}); $val=if($e.Count){$e[0].Substring(5)}elseif($cb.Count){$cb[0].Substring(9)}else{''}; $x=Read-Num $val; $c=@(); if($null -ne $x -and $x -ne 0){$c=[M]::One($x,(Get-Half $val),$used)}
 [pscustomobject]@{Name=$s.name;Category=$s.path;Value=$val;Unit=(@($s.ctl|?{$_ -like 'STATIC|*'})[2] -replace 'STATIC\|','');FloatMatchesOutsideTables=$c.Count;Candidate=if($c.Count -eq 1){'0x'+$c[0].ToString('X6')}else{''}} }
$sc|Export-Csv -NoTypeInformation -Encoding UTF8 "$PSScriptRoot\..\Boss302_scalars.csv"
"scalars $(@($sc).Count), one-candidate $(@($sc|?{$_.Candidate}).Count), blank value $(@($sc|?{$_.Value -eq ''}).Count)"
$gaps=@();$i=0;while($i -lt $used.Length){ if($used[$i]){$i++;continue};$j=$i;while($j -lt $used.Length -and !$used[$j]){$j++}; if($j-$i -ge 16){$gaps+=[pscustomobject]@{Start='0x'+(0x180000+4*$i).ToString('X6');End='0x'+(0x17FFFF+4*$j).ToString('X6');Bytes=4*($j-$i)}};$i=$j }
$gaps|Export-Csv -NoTypeInformation -Encoding UTF8 "$PSScriptRoot\..\Boss302_unmapped_regions.csv"
"covered $(4*@($used|?{$_}).Count) of $(4*$used.Length) bytes; gaps>=64B $($gaps.Count)"; $gaps|sort Bytes -desc|select -First 8|%{"  $($_.Start)-$($_.End) $($_.Bytes)"}
"RESULT:"; $rows|group Confidence|%{"  $($_.Count) $($_.Name)"}
"factors:"; $rows|?{$_.Address}|group DisplayFactor|sort Count -desc|select -First 12|%{"  $($_.Count) $($_.Name)"}
"AMBIGUOUS:"; $rows|?{$_.Confidence -eq 'Ambiguous'}|%{"  $($_.Name) :: $($_.OtherCandidates)"}|select -First 75


