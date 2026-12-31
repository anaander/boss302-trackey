param([int]$Shard,[int]$Of)
$ErrorActionPreference='Stop'; $d="$PSScriptRoot"; $ci=[Globalization.CultureInfo]::InvariantCulture
(Get-Process -Id $PID).PriorityClass='BelowNormal'; $sw=[Diagnostics.Stopwatch]::StartNew()
Add-Type -TypeDefinition (Get-Content -Raw "$d\match.cs") -ReferencedAssemblies System.Core
[M]::Hi=0x1B5000; [M]::Init("$d\factory\image.bin")
function Read-Num($s){ $x=0.0; if([double]::TryParse(($s -replace ',',''),'Float',$ci,[ref]$x)){$x}else{$null} }
function Get-Half($s){ $q=$s -replace ',',''; $i=$q.IndexOf('.'); if($i -lt 0){0.5}else{0.5*[Math]::Pow(10,-($q.Length-$i-1))} }
$recs=@(Get-Content -Encoding utf8 "$d\params_factory.jsonl"|%{$_|ConvertFrom-Json}|?{$_.grid}); $out=@()
for($z=$Shard;$z -lt $recs.Count;$z+=$Of){ $r=$recs[$z];$g=$r.grid;$R0=$g.rows-1;$C0=$g.cols-1;$bad=0
 $v=New-Object Collections.Generic.List[double];$h=New-Object Collections.Generic.List[double]
 for($i=1;$i -le $R0;$i++){for($j=1;$j -le $C0;$j++){$x=Read-Num $g.cells[$i][$j];if($null -eq $x){$bad++;$x=0};$v.Add($x);$h.Add((Get-Half ([string]$g.cells[$i][$j])))}}
 $dist=@($v|sort -Unique).Count;$hits=@();$axis=''
 if(!$bad -and $v.Count){
  $al=if($C0 -eq 1){@(1..$R0|%{[string]$g.cells[$_][0]})}elseif($R0 -eq 1){@(1..$C0|%{[string]$g.cells[0][$_]})}else{@()}
  $an=@($al|%{Read-Num $_})
  if($al.Count -gt 1 -and $an -notcontains $null){ $pv=New-Object Collections.Generic.List[double];$ph=New-Object Collections.Generic.List[double]
   for($i=0;$i -lt $al.Count;$i++){$pv.Add($an[$i]);$ph.Add((Get-Half $al[$i]));$pv.Add($v[$i]);$ph.Add($h[$i])}
   $f=@([M]::Find($pv.ToArray(),$ph.ToArray(),$pv.Count,1,$false,200,$false)|?{$_.St -eq 4 -and $_.Off -eq 0}); if($f.Count){$axis='paired';foreach($q in $f){$q.A+=4;$q.St=8};$hits=$f} }
  if(!$axis){ $free=$dist -ge 4; $hits=@([M]::Find($v.ToArray(),$h.ToArray(),$R0,$C0,$free,200,$free)) } }
 $id=[regex]::Match($r.title,'\] (\d+) -').Groups[1].Value
 $out+=[pscustomobject]@{node=$r.node;id=$id;ok=$r.ok;name=$r.name;path=$r.path;rows=$R0;cols=$C0;distinct=$dist;nonnum=$bad;n=@($hits|%{$_.A}|sort -Unique).Count;axis=$axis;addr=(@($hits|%{$_.A.ToString('X6')}|select -Unique -First 40) -join ' ');type=(@($hits|%{"$($_.T)/$($_.St)/$($_.Ord)"}|sort -Unique) -join ' ');ks=(@($hits|%{$_.K.ToString('G5',$ci)}|sort -Unique|select -First 4) -join ' ')} }
$out|Export-Csv -NoTypeInformation -Encoding UTF8 "$d\fm_$Shard.csv"; "shard $Shard : $($out.Count) tables in $([int]$sw.Elapsed.TotalSeconds)s"
