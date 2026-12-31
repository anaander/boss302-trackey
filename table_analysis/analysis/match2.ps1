$ErrorActionPreference='Stop'; $d="$PSScriptRoot"; $ci=[Globalization.CultureInfo]::InvariantCulture
Add-Type -TypeDefinition (Get-Content -Raw "$d\match.cs") -ReferencedAssemblies System.Core
[M]::Init("$d\image.bin")
function Read-Num($s){ $x=0.0; if([double]::TryParse(($s -replace ',',''),'Float',$ci,[ref]$x)){$x}else{$null} }
function Get-Half($s){ $q=$s -replace ',',''; $i=$q.IndexOf('.'); if($i -lt 0){0.5}else{0.5*[Math]::Pow(10,-($q.Length-$i-1))} }
$rec=@{}; Get-Content -Encoding utf8 "$d\params.jsonl" | %{ $_ | ConvertFrom-Json } | ?{$_.grid} | %{$rec[[int]$_.node]=$_}
$t=Import-Csv "$d\match1.csv"
foreach($r in $t){ $r | Add-Member axisaddr '' ; $r | Add-Member how ''
 $g=$rec[[int]$r.node].grid; $R0=[int]$r.rows;$C0=[int]$r.cols
 $ys=@(1..$R0|%{Read-Num $g.cells[$_][0]}); $xs=@(1..$C0|%{Read-Num $g.cells[0][$_]})
 $yh=@(1..$R0|%{Get-Half ([string]$g.cells[$_][0])}); $xh=@(1..$C0|%{Get-Half ([string]$g.cells[0][$_])})
 if($r.nonnum -ne '0'){continue}
 # interleaved pair test for 1-D tables that are not already axis-paired
 $ax=if($C0 -eq 1){$ys}elseif($R0 -eq 1){$xs}else{$null}; $ah=if($C0 -eq 1){$yh}else{$xh}
 if($r.axis -ne 'paired' -and $ax -and $ax -notcontains $null -and $ax.Count -gt 1){
  $v=[Collections.Generic.List[double]]::new();$h=[Collections.Generic.List[double]]::new()
  for($i=0;$i -lt $ax.Count;$i++){ $cell=if($C0 -eq 1){$g.cells[$i+1][1]}else{$g.cells[1][$i+1]}; $v.Add($ax[$i]);$h.Add($ah[$i]);$v.Add((Read-Num $cell));$h.Add((Get-Half ([string]$cell))) }
  $f=[M]::Find($v.ToArray(),$h.ToArray(),$v.Count,1,$false,200,$false) | ?{$_.St -eq 4 -and $_.Off -eq 0}
  if($f){$r.axis='paired';$r.n=@($f).Count;$r.addr=(@($f|select -First 40|%{($_.A+4).ToString('X6')}) -join ' ');$r.type='f32/8/1d'} }
 # separate axis arrays
 if($r.axis -ne 'paired'){ $o=@()
  foreach($p in @(@('y',$ys,$yh),@('x',$xs,$xh))){ $a=$p[1]; if($a.Count -gt 2 -and $a -notcontains $null -and @($a|sort -Unique).Count -gt 2){ $f=[M]::Find([double[]]$a,[double[]]$p[2],$a.Count,1,$true,60,$false)|?{$_.St -eq 4}; $o+="$($p[0]):"+(@($f|select -First 8|%{$_.A.ToString('X6')+'*'+$_.K.ToString('G4',$ci)}) -join ',') } }
  $r.axisaddr=$o -join ' ' } }
$t | Export-Csv -NoTypeInformation -Encoding UTF8 "$d\match2.csv"
"unique $(@($t|?{$_.n -eq 1}).Count) multi<=8 $(@($t|?{[int]$_.n -gt 1 -and [int]$_.n -le 8}).Count) many $(@($t|?{[int]$_.n -gt 8}).Count) none $(@($t|?{$_.n -eq 0}).Count)"
"none:"; $t|?{$_.n -eq 0}|%{"$($_.node) $($_.name) $($_.rows)x$($_.cols) d=$($_.distinct)"}
"== stock/TK pairs where both unique (delta = TK - stock)"
$by=@{}; $t|%{ $k=($_.name -replace '\s*-?\s*Track Key\s*',' ' -replace '\s+',' ').Trim(); $tk=$_.name -match 'Track Key'; if(!$by[$k]){$by[$k]=@{s=@();t=@()}}; if($tk){$by[$k].t+=$_}else{$by[$k].s+=$_} }
$pairs=$by.GetEnumerator()|?{$_.Value.s.Count -eq 1 -and $_.Value.t.Count -eq 1}
"name pairs: $(@($pairs).Count)"
$pairs|?{$_.Value.s[0].n -eq 1 -and $_.Value.t[0].n -eq 1}|%{ $x=[Convert]::ToInt32($_.Value.s[0].addr,16);$y=[Convert]::ToInt32($_.Value.t[0].addr,16); "{0:X6} {1:X6} {2} {3}x{4} {5}" -f $x,$y,($y-$x),$_.Value.s[0].rows,$_.Value.s[0].cols,$_.Key }|sort|select -First 90
"== multi 2..8"; $t|?{[int]$_.n -gt 1 -and [int]$_.n -le 8}|%{"$($_.node) $($_.name) $($_.rows)x$($_.cols) :: $($_.addr)"}|select -Skip 38 -First 130
"== many"; $t|?{[int]$_.n -gt 8}|%{"$($_.node) $($_.name) $($_.rows)x$($_.cols) d=$($_.distinct) n=$($_.n) $($_.axis) $($_.axisaddr)"}|%{$_.Substring(0,[Math]::Min(150,$_.Length))}|select -First 70
