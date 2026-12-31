param([string]$W)
. "$PSScriptRoot\vlib.ps1"
Add-Type -TypeDefinition @"
using System;using System.Collections.Generic;
public static class X{static float F(byte[] b,int o){return BitConverter.ToSingle(new byte[]{b[o+3],b[o+2],b[o+1],b[o]},0);}
public static List<string> Go(byte[] b,int hi,double[] a,double[] h){var o=new List<string>();int n=a.Length;double[] ks={1,0.7375621,0.0220462,0.1450377};
 foreach(double k in ks)for(int p=0x180000;p+8*n<=hi;p+=4){
  bool f=true,r=true;for(int i=0;i<n&&(f||r);i++){if(f&&!(Math.Abs(F(b,p+8*i)*k-a[i])<=h[i]*1.02+Math.Abs(a[i])*2e-5&&F(b,p+8*i+4)==i))f=false;int j=n-1-i;if(r&&!(Math.Abs(F(b,p+8*i)*k-a[j])<=h[j]*1.02+Math.Abs(a[j])*2e-5&&F(b,p+8*i+4)==j))r=false;}
  if(f)o.Add("idx "+p.ToString("X6")+" k"+k);else if(r)o.Add("idxrev "+p.ToString("X6")+" k"+k);
  bool q=true;for(int i=0;i<n&&q;i++)if(!(Math.Abs(F(b,p+4*i)*k-a[i])<=h[i]*1.02+Math.Abs(a[i])*2e-5))q=false;if(q)o.Add("plain "+p.ToString("X6")+" k"+k);}
 return o;}}
"@
if($W -eq 'tk'){$b=[IO.File]::ReadAllBytes("$d\image.bin");$hi=0x1C5000;$js="$d\params.jsonl";$mp="$PSScriptRoot\..\Boss302_table_map.csv"}else{$b=[IO.File]::ReadAllBytes("$d\factory\image.bin");$hi=0x1B5000;$js="$d\params_factory.jsonl";$mp="$PSScriptRoot\..\Boss302_factory_table_map.csv"}
$adr=@{};Import-Csv $mp|?{$_.HPT_ID}|%{$adr[$_.HPT_ID]=$_};$cache=@{};$out=@()
foreach($r in Get-Content -Encoding utf8 $js|%{$_|ConvertFrom-Json}|?{$_.grid -and $_.grid.rows -gt 3 -and $_.grid.cols -gt 3}){$g=$r.grid;$id=[regex]::Match($r.title,'\] (\d+) -').Groups[1].Value
 foreach($s in 'row','col'){$l=if($s -eq 'row'){@(1..($g.rows-1)|%{$g.cells[$_][0]})}else{@(1..($g.cols-1)|%{$g.cells[0][$_]})};$key=$l -join '|'
  if(!$cache.ContainsKey($key)){$v=@();$h=@();$bad=$false;foreach($c in $l){$x=0.0;$q=([string]$c)-replace ',','';if(![double]::TryParse($q,'Float',$ci,[ref]$x)){$bad=$true};$v+=$x;$i=$q.IndexOf('.');$h+=if($i -lt 0){0.5}else{0.5*[Math]::Pow(10,-($q.Length-$i-1))}};$cache[$key]=if($bad -or @($v|sort -Unique).Count -lt 3){'n/a'}else{[X]::Go($b,$hi,[double[]]$v,[double[]]$h) -join '; '}}
  $out+=[pscustomobject]@{File=$W;HPT_ID=$id;Name=$r.name;TableAddress=$adr[$id].Address;Axis=$s;Values=$key;Match=$cache[$key]}}}
$out|Export-Csv -NoTypeInformation -Encoding UTF8 "$d\axes_$W.csv"
$t=@($out|?{$_.Match -ne 'n/a'});"$W axes testable $($t.Count): one idx $(@($t|?{[regex]::Matches($_.Match,'idx').Count -eq 1}).Count), several idx $(@($t|?{[regex]::Matches($_.Match,'idx').Count -gt 1}).Count), plain only $(@($t|?{$_.Match -and $_.Match -notmatch 'idx'}).Count), none $(@($t|?{!$_.Match}).Count)"
$t|?{$_.Name -match '^(Spark MBT - VCT Mapped Point 0 |Spark Borderline Knock - VCT Mapped Point 0 |Indicated Engine Torque - VCT Mapped Point 0 |Indicated Engine Torque Inverse - VCT Mapped Point 0 |Knock Retard Limit$|Driver Demand|MAF Temp Comp|Fuel Base Cold vs)'}|%{"  $($_.Name) $($_.Axis) :: $($_.Match) :: $($_.Values)"}
"none examples:";$t|?{!$_.Match}|select -First 6|%{"  $($_.Name) $($_.Axis) $($_.Values)"}
