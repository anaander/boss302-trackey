using System;using System.Text;using System.Linq;using System.Collections.Generic;using System.Windows.Automation;using System.Threading;using System.Diagnostics;
public static class S{
 [System.Runtime.InteropServices.DllImport("user32.dll")]static extern IntPtr GetParent(IntPtr h);static bool inTable(IntPtr h){for(int i=0;i<8&&h!=IntPtr.Zero;i++){if(N.Txt(h).StartsWith("["))return true;h=GetParent(h);}return false;}
 public static AutomationElement Cur=null;
 public class Leaf{public AutomationElement E;public string Name,Path;}
 public static List<Leaf> Leaves(IntPtr tree){var o=new List<Leaf>();Walk(AutomationElement.FromHandle(tree),"",o);return o;}
 static void Walk(AutomationElement e,string p,List<Leaf> o){foreach(AutomationElement k in e.FindAll(TreeScope.Children,new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.TreeItem))){string n=k.Current.Name;string q=p==""?n:p+" > "+n;object x;bool folder=k.TryGetCurrentPattern(ExpandCollapsePattern.Pattern,out x)&&((ExpandCollapsePattern)x).Current.ExpandCollapseState!=ExpandCollapseState.LeafNode;if(folder)Walk(k,q,o);else o.Add(new Leaf{E=k,Name=n,Path=q});}}
 static string J(string s){return "\""+(s??"").Replace("\\","\\\\").Replace("\"","\\\"").Replace("\r","").Replace("\n","\\n").Replace("\t"," ")+"\"";}
 public static string Title(IntPtr m){foreach(var k in N.Kids(m)){var t=N.Txt(k);if(t.StartsWith("["))if(t.Contains("] ")&&t!="[Text Filter]")return t;}return "";}
 public static string Grab(IntPtr m,IntPtr tree,int idx,string name,int wait){
  var sw=Stopwatch.StartNew();if(Cur!=null)((SelectionItemPattern)Cur.GetCurrentPattern(SelectionItemPattern.Pattern)).Select();else N.Sel(tree,idx);string t="";
  while(sw.ElapsedMilliseconds<wait){t=Title(m);if(t.EndsWith(" - "+name))break;Thread.Sleep(40);}
  bool ok=t.EndsWith(" - "+name);Thread.Sleep(60);
  var sb=new StringBuilder("{\"node\":"+idx+",\"name\":"+J(name)+",\"title\":"+J(t)+",\"ok\":"+(ok?"true":"false"));
  var ctl=new List<string>();string grid=null;
  foreach(var k in N.Kids(m)){string c=N.Cls(k);if(!c.StartsWith("WindowsForms10.Window"))c=c.ToUpperInvariant();N.R r;N.GetWindowRect(k,out r);
   if(c.Contains("EDIT")||c.Contains("COMBOBOX")||c.Contains("STATIC")||c.Contains("BUTTON")){string v="";try{v=N.Acc(k).get_accValue(0);}catch{}if(string.IsNullOrEmpty(v))v=N.Txt(k);ctl.Add(J(c.Split('.')[1]+"|"+v));continue;}
   if(!c.StartsWith("WindowsForms10.Window"))continue;
   AutomationElement e;try{e=AutomationElement.FromHandle(k);}catch{continue;}
   if(!e.Current.ClassName.Contains("FlexGrid")){try{var a=N.Acc(k);int n=a.accChildCount;N.R q;N.GetWindowRect(k,out q);if(n>=15&&inTable(k)){foreach(AutomationElement x in e.FindAll(TreeScope.Children,new PropertyCondition(AutomationElement.ControlTypeProperty,ControlType.Text)))ctl.Add(J("UNIT|"+x.Current.Name));}}catch{}continue;}
   var cr=new CacheRequest();cr.Add(ValuePattern.Pattern);cr.Add(ValuePattern.ValueProperty);cr.Add(GridItemPattern.Pattern);cr.Add(GridItemPattern.RowProperty);cr.Add(GridItemPattern.ColumnProperty);
   var gp=(GridPattern)e.GetCurrentPattern(GridPattern.Pattern);int R=gp.Current.RowCount,C=gp.Current.ColumnCount;var cells=new string[R,C];int got=0;
   using(cr.Activate()){foreach(AutomationElement x in e.FindAll(TreeScope.Descendants,new PropertyCondition(AutomationElement.IsGridItemPatternAvailableProperty,true))){try{int rr=(int)x.GetCachedPropertyValue(GridItemPattern.RowProperty),cc=(int)x.GetCachedPropertyValue(GridItemPattern.ColumnProperty);cells[rr,cc]=(string)x.GetCachedPropertyValue(ValuePattern.ValueProperty);got++;}catch{}}}
   var g=new StringBuilder("{\"rows\":"+R+",\"cols\":"+C+",\"got\":"+got+",\"cells\":[");for(int i=0;i<R;i++){g.Append(i>0?",[":"[");for(int j=0;j<C;j++)g.Append((j>0?",":"")+J(cells[i,j]));g.Append("]");}g.Append("]}");grid=g.ToString();}
  sb.Append(",\"ctl\":["+string.Join(",",ctl)+"],\"grid\":"+(grid??"null")+",\"ms\":"+sw.ElapsedMilliseconds+"}");return sb.ToString();}
}




