. "$PSScriptRoot\load.ps1"
if((Get-Process 'VCM Editor').MainWindowTitle -notmatch 'boss 302 file\.hpt'){throw 'wrong file open'}
$leafs=@([S]::Leaves($t)|?{$_.Path -notlike 'Operating System*'}); "leaves $($leafs.Count)"
$q=$leafs|?{$_.Name -eq 'Idle RPM Adder vs. ECT'}|select -First 1; [S]::Cur=$q.E; $j=[S]::Grab($m,$t,0,$q.Name,2000); if($j -notmatch '350\.00'){throw "table self-test failed: $j"}
$q=$leafs|?{$_.Name -eq 'Engine Size'}|select -First 1; [S]::Cur=$q.E; $j=[S]::Grab($m,$t,0,$q.Name,350); if($j -notmatch 'EDIT\|5\.0'){throw "scalar self-test failed: $j"}
"self-tests passed"
$w=New-Object IO.StreamWriter("$d\params_factory.jsonl",$false,(New-Object Text.UTF8Encoding $false)); $n=0;$tb=0;$err=0
foreach($q in $leafs){ $n++
 try{ [S]::Cur=$q.E; $j=[S]::Grab($m,$t,$n,$q.Name,400); if($j -match '"grid":\{'){$tb++}; $w.WriteLine($j.Substring(0,$j.Length-1)+',"path":'+(ConvertTo-Json $q.Path -Compress)+'}') }catch{ $err++; "ERR $n $($q.Name): $($_.Exception.Message)" }
 if($n%100 -eq 0){$w.Flush();"$n done, $tb tables, $err errors"} }
$w.Close(); "FINISHED leaves=$n tables=$tb errors=$err"; "title now: $((Get-Process 'VCM Editor').MainWindowTitle)"
