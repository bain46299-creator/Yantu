package app.yantu.localmap;

import java.util.Locale;
import static app.yantu.localmap.Travel.Place;

/** Foreground progress along a single walking or cycling leg. */
final class Guidance {
    static final class Cue {
        final String title, detail;
        final int instruction;
        Cue(String title,String detail,int index) {this.title=title; this.detail=detail; instruction=index;}
    }
    private final Services.Trip route;
    private final double[] meters;
    private double previous;
    private int cursor;

    Guidance(Services.Trip t) {
        if(t==null || !t.canGuide || t.turns.size()!=t.steps.size())
            throw new IllegalArgumentException("Route cannot be guided");
        route=t;
        meters=new double[t.path.size()];
        for(int i=1;i<meters.length;i++)
            meters[i]=meters[i-1]+t.path.get(i-1).distance(t.path.get(i))*1000;
    }
    private static double dx(double lon,double origin) {
        return Math.IEEEremainder(lon-origin,360);
    }
    static String distance(double m) {
        if(!Double.isFinite(m) || m<0) m=0;
        if(m>=999.5) return String.format(Locale.CHINA,"%.1f 公里",m/1000);
        return Math.round(m)+" 米";
    }
    Cue update(Place here,double accuracy,long ageMs) {
        if(here==null || !(accuracy>0 && accuracy<=40) || ageMs>12000 || ageMs< -5000)
            return new Cue("等待精确定位","请在开阔处等候，或检查定位权限",-1);
        double xscale=111320*Math.cos(Math.toRadians(here.lat)), closest=Double.MAX_VALUE;
        double along=0;
        int index=cursor;
        int start=Math.max(0,cursor-10);
        while(start>0 && meters[start]>previous-40) start--;
        // Limit the search at intersections. Do not jump to a distant leg of a loop.
        for(int i=start;i<meters.length-1 && meters[i]<=previous+600;i++) {
            Place a=route.path.get(i), b=route.path.get(i+1);
            double ax=dx(a.lon,here.lon)*xscale, ay=(a.lat-here.lat)*111320;
            double bx=dx(b.lon,a.lon)*xscale, by=(b.lat-a.lat)*111320;
            double fraction=Math.max(0,Math.min(1,-(ax*bx+ay*by)/Math.max(.01,bx*bx+by*by)));
            double gap=Math.hypot(ax+fraction*bx,ay+fraction*by);
            double projected=meters[i]+(meters[i+1]-meters[i])*fraction;
            if(gap<closest && projected>=previous-35 && projected<=previous+650) {
                index=i; along=projected; closest=gap;
            }
        }
        if(closest>Math.max(26,accuracy*1.4))
            return new Cue("未匹配到路线","请核对所在道路，必要时重新规划",-1);
        previous=along; cursor=index;
        double left=meters[meters.length-1]-along;
        if(left<16 && closest<20 && accuracy<=20)
            return new Cue("已接近目的地","请核对实际位置",route.steps.size());
        for(int i=1;i<route.turns.size()-1;i++) {
            double next=meters[route.turns.get(i)]-along;
            if(next>1) return new Cue(distance(next)+"后，"+route.steps.get(i),"剩余 "+distance(left),i);
        }
        return new Cue("沿路线前往目的地","剩余 "+distance(left),route.steps.size()-1);
    }
}
