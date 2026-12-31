. "$PSScriptRoot\load.ps1"
$o="$d\params.jsonl"; $w=New-Object IO.StreamWriter($o,$false,(New-Object Text.UTF8Encoding $false)); $n=0;$tb=0;$err=0
$p=@($items|%{,($_ -split "`t")}); $path=@{}
for($i=0;$i -lt $p.Count;$i++){ $lv=[int]$p[$i][1]; $path[$lv]=$p[$i][2]
 if($i+1 -lt $p.Count -and [int]$p[$i+1][1] -gt $lv){continue}
 $full=((0..$lv|%{$path[$_]}) -join ' > ')
 try{ $j=[S]::Grab($m,$t,[int]$p[$i][0],$p[$i][2],350); if($j -match '"grid":\{'){$tb++}
  $w.WriteLine($j.Substring(0,$j.Length-1)+',"path":'+(ConvertTo-Json $full -Compress)+'}') }catch{ $err++; "ERR node $($p[$i][0]) $($p[$i][2]): $($_.Exception.Message)" }
 $n++; if($n%100 -eq 0){$w.Flush();"$n done, $tb tables, $err errors"} }
$w.Close(); "FINISHED leaves=$n tables=$tb errors=$err"
