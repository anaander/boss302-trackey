using System;using System.Text;using System.Collections.Generic;using System.Runtime.InteropServices;using System.Drawing;using Accessibility;
public static class N{
 public delegate bool P(IntPtr h,IntPtr l);
 [DllImport("user32.dll")]static extern bool EnumChildWindows(IntPtr h,P p,IntPtr l);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern int GetClassName(IntPtr h,StringBuilder s,int n);
 [DllImport("user32.dll",CharSet=CharSet.Unicode)]static extern int GetWindowText(IntPtr h,StringBuilder s,int n);
 [DllImport("user32.dll")]public static extern bool IsWindowVisible(IntPtr h);
 [DllImport("user32.dll")]public static extern bool GetWindowRect(IntPtr h,out R r);
 [DllImport("user32.dll")]public static extern bool PrintWindow(IntPtr h,IntPtr dc,uint f);
 [DllImport("user32.dll")]public static extern bool SetProcessDPIAware();
 [DllImport("oleacc.dll")]static extern int AccessibleObjectFromWindow(IntPtr h,uint id,ref Guid g,[MarshalAs(UnmanagedType.Interface)]out object o);
 public struct R{public int L,T,Rt,B;}
 public static string Cls(IntPtr h){var c=new StringBuilder(256);GetClassName(h,c,256);return c.ToString();}
 public static string Txt(IntPtr h){var c=new StringBuilder(512);GetWindowText(h,c,512);return c.ToString();}
 public static List<IntPtr> Kids(IntPtr h){var o=new List<IntPtr>();EnumChildWindows(h,(k,l)=>{if(IsWindowVisible(k))o.Add(k);return true;},IntPtr.Zero);return o;}
 public static IntPtr Tree(IntPtr h){foreach(var k in Kids(h))if(Cls(k).Contains("SysTreeView32"))return k;return IntPtr.Zero;}
 public static IAccessible Acc(IntPtr h){var g=new Guid("618736e0-3c3d-11cf-810c-00aa00389b71");object o;AccessibleObjectFromWindow(h,0xFFFFFFFC,ref g,out o);return (IAccessible)o;}
 public static List<string> Read(IntPtr h){var a=Acc(h);var o=new List<string>();int n=a.accChildCount;for(int i=1;i<=n;i++){string s="",v="";try{s=a.get_accName(i);}catch{}try{v=a.get_accValue(i);}catch{}o.Add(i+"\t"+v+"\t"+s);}return o;}
 public static void Sel(IntPtr h,int i){Acc(h).accSelect(3,i);}
 public static void Shot(IntPtr h,string f){R r;GetWindowRect(h,out r);using(var b=new Bitmap(Math.Max(1,r.Rt-r.L),Math.Max(1,r.B-r.T))){using(var g=Graphics.FromImage(b)){var dc=g.GetHdc();PrintWindow(h,dc,2);g.ReleaseHdc(dc);}b.Save(f);}}
}
