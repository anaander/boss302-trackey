using System;using System.Linq;using System.Collections.Generic;
public static class M{
 public class H{public int A;public string T;public int St;public string Ord;public double K;public double Off;public bool Ax;}
 public static byte[] B;public static int Lo=0x180000,Hi=0x1C5000;static double[][] Vals;
 static string[] nm={"f32","s16","u16","u8","s8"};static int[] sz={4,2,2,1,1};
 public static void Init(string f){B=System.IO.File.ReadAllBytes(f);Vals=new double[5][];for(int t=0;t<5;t++){int n=(Hi-Lo)/sz[t];var v=new double[n];for(int i=0;i<n;i++){int o=Lo+i*sz[t];v[i]=t==0?BitConverter.ToSingle(new byte[]{B[o+3],B[o+2],B[o+1],B[o]},0):t==1?(short)((B[o]<<8)|B[o+1]):t==2?((B[o]<<8)|B[o+1]):t==3?(int)B[o]:(int)(sbyte)B[o];if(double.IsNaN(v[i])||double.IsInfinity(v[i]))v[i]=1e300;}Vals[t]=v;}}
 // v values, h half display unit, idx element index multipliers
 static bool Test(double[] a,int s,double[] v,double[] h,int[] ix,int pv,bool free,double kf,double off,out double k){
  k=kf;double x=a[s+ix[pv]];if(free){if(x==0||Math.Abs(x)>1e200)return false;k=v[pv]/x;double ak=Math.Abs(k);if(ak<1e-9||ak>1e9)return false;}
  double av=Math.Abs(v[pv]);for(int i=0;i<v.Length;i++){double tol=h[i]*1.02+(free?h[pv]*Math.Abs(v[i])/Math.Max(av,1e-12):0)+Math.Abs(v[i])*2e-6;if(!(Math.Abs(a[s+ix[i]]*k+off-v[i])<=tol))return false;}return true;}
 public static bool Check(int addr,double[] v,double[] h,int st,double k){int s=(addr-Lo)/4;if(((addr-Lo)&3)!=0||s<0||s+(v.Length-1)*st/4>=Vals[0].Length)return false;for(int i=0;i<v.Length;i++)if(!(Math.Abs(Vals[0][s+i*st/4]*k-v[i])<=h[i]*1.02+Math.Abs(v[i])*1e-5))return false;return true;}
 public static double At(int addr){return Vals[0][(addr-Lo)/4];}
 public static List<int> One(double x,double h,bool[] used){var o=new List<int>();for(int i=0;i<Vals[0].Length;i++)if(!used[i]&&Math.Abs(Vals[0][i]-x)<=h*1.001)o.Add(Lo+4*i);return o;}
 public static List<H> Find(double[] v,double[] h,int R,int C,bool free,int max,bool ints){
  var o=new List<H>();int n=v.Length,pv=0;for(int i=1;i<n;i++)if(Math.Abs(v[i])>Math.Abs(v[pv]))pv=i;
  for(int t=0;t<(ints?5:1);t++)for(int st=1;st<=((R==1||C==1)?2:1);st++)for(int od=0;od<((R>1&&C>1)?2:1);od++){
   var ix=new int[n];for(int r=0;r<R;r++)for(int c=0;c<C;c++)ix[r*C+c]=st*(od==0?r*C+c:c*R+r);
   int span=ix.Max();var a=Vals[t];
   for(int s=0;s+span<a.Length;s++){double k;bool ok=Test(a,s,v,h,ix,pv,free,1,0,out k);double off=0;
    if(!ok&&t==0){k=1.8;off=32;ok=Test(a,s,v,h,ix,pv,false,1.8,32,out k);}
    if(ok){o.Add(new H{A=Lo+s*sz[t],T=nm[t],St=st*sz[t],Ord=(R>1&&C>1)?(od==0?"row":"col"):"1d",K=k,Off=off});if(o.Count>=max)return o;}}}
  return o;}
}



