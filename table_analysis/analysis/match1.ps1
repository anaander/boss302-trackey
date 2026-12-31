$ErrorActionPreference='Stop'; $d="$PSScriptRoot"; $ci=[Globalization.CultureInfo]::InvariantCulture
Add-Type -TypeDefinition (Get-Content -Raw "$d\match.cs") -ReferencedAssemblies System.Core
[M]::Init("$d\image.bin")
function Read-Num($s){ $x=0.0; if([double]::TryParse(($s -replace ',',''),'Float',$ci,[ref]$x)){$x}else{$null} }
function Get-Half($s){ $q=$s -replace ',',''; $i=$q.IndexOf('.'); if($i -lt 0){0.5}else{0.5*[Math]::Pow(10,-($q.Length-$i-1))} }
$recs=Get-Content -Encoding utf8 "$d\params.jsonl" | %{ $_ | ConvertFrom-Json } | ?{$_.grid}
$out=New-Object Collections.ArrayList
foreach($r in $recs){ $R0=$r.grid.rows-1;$C0=$r.grid.cols-1;$c=$r.grid.cells;$v=New-Object Collections.Generic.List[double];$h=New-Object Collections.Generic.List[double];$bad=0
 for($i=1;$i -le $R0;$i++){for($j=1;$j -le $C0;$j++){$x=Read-Num $c[$i][$j];if($null -eq $x){$bad++;$x=0};$v.Add($x);$h.Add((Get-Half ([string]$c[$i][$j])))}}
 $ys=@(1..$R0|%{Read-Num $c[$_][0]});$xs=@(1..$C0|%{Read-Num $c[0][$_]})
 $dist=@($v|sort -Unique).Count; $hits=@()
 if($bad -eq 0 -and $R0*$C0 -gt 0){ $free=$dist -ge 4; $hits=@([M]::Find($v.ToArray(),$h.ToArray(),$R0,$C0,$free,200,($dist -ge 4))) }
 $axis=''; $ax=if($C0 -eq 1){$ys}elseif($R0 -eq 1){$xs}else{$null}
 if($ax -and $ax -notcontains $null -and $ax.Count -gt 1){ $axh=[double[]]@($ax|%{0.5}); $good=@()
  foreach($q in $hits){ if($q.T -eq 'f32' -and $q.St -eq 8){ foreach($z in [M]::Find([double[]]$ax,$axh,$ax.Count,1,$false,200,$false)){ if($z.St -eq 8 -and $z.A -eq $q.A-4){$q.Ax=$true;$good+=$q} } } }
  if($good.Count){$hits=$good;$axis='paired'} }
 $id=[regex]::Match($r.title,'\] (\d+) -').Groups[1].Value
 [void]$out.Add([pscustomobject]@{node=$r.node;id=$id;name=$r.name;path=$r.path;rows=$R0;cols=$C0;distinct=$dist;nonnum=$bad;n=$hits.Count;axis=$axis;addr=(@($hits|select -First 12|%{$_.A.ToString('X6')}) -join ' ');type=(@($hits|%{"$($_.T)/$($_.St)/$($_.Ord)"}|sort -Unique) -join ' ');k=if($hits.Count){$hits[0].K.ToString('G6',$ci)}else{''};off=if($hits.Count){$hits[0].Off}else{''}}) }
$out | Export-Csv -NoTypeInformation -Encoding UTF8 "$d\match1.csv"
"tables $($out.Count)  unique $(@($out|?{$_.n -eq 1}).Count)  multi $(@($out|?{$_.n -gt 1}).Count)  none $(@($out|?{$_.n -eq 0}).Count)  nonnumeric $(@($out|?{$_.nonnum}).Count)"
"types (unique):"; $out|?{$_.n -eq 1}|group type|sort Count -desc|%{"$($_.Count) $($_.Name)"}
"scales (unique):"; $out|?{$_.n -eq 1}|group {[double]::Parse($_.k,$ci).ToString('G4',$ci)}|sort Count -desc|select -First 25|%{"$($_.Count) k=$($_.Name)"}
"NONE with distinct>=4:"; $out|?{$_.n -eq 0 -and $_.distinct -ge 4}|select -First 60|%{"$($_.node) $($_.name) $($_.rows)x$($_.cols) d=$($_.distinct) nn=$($_.nonnum)"}
"MULTI sample:"; $out|?{$_.n -gt 1}|select -First 45|%{"$($_.node) $($_.name) $($_.rows)x$($_.cols) d=$($_.distinct) n=$($_.n) $($_.axis) :: $($_.addr.Substring(0,[Math]::Min(48,$_.addr.Length)))"}
"title mismatch:"; $recs|?{-not $_.ok}|%{"$($_.node) $($_.name) <> $($_.title)"}
