package app.yantu.localmap;

import android.animation.ValueAnimator;
import android.content.Context;
import android.view.*;
import android.widget.*;
import java.util.function.IntConsumer;

/** The top edge, map tools and credit move together, independent of the content scroll. */
final class Sheet extends LinearLayout {
    private final float density;
    private final IntConsumer onHeight;
    private final int slop;
    private final Choreographer choreographer=Choreographer.getInstance();
    private long previous;
    private VelocityTracker history;
    private float from, down, v, target;
    private boolean dragging, eligible, running;
    private int min, middle, level=1;
    private ScrollView content;

    public Sheet(Context c) { this(c,height->{}); }
    @Override public boolean performClick() {
        super.performClick(); open(level==0?1:0); return true;
    }
    Sheet(Context c, IntConsumer callback) {
        super(c);
        onHeight=callback;
        density=c.getResources().getDisplayMetrics().density;
        slop=ViewConfiguration.get(c).getScaledTouchSlop();
        setOrientation(VERTICAL);
        setClickable(true);
        setClipToOutline(true);
    }
    void configure(ScrollView body, int collapsed, int half, int initial) {
        content=body;
        min=collapsed; middle=half;
        open(initial);
    }
    int level() { return level; }
    private float at(int index) {
        if (index==2) return 0;
        return Math.max(0,getHeight()-(index==0?min:middle));
    }
    private void place(float offset) {
        setTranslationY(offset);
        onHeight.accept(Math.round(getHeight()-offset));
    }
    @Override protected void onSizeChanged(int w,int h,int oldW,int oldH) {
        super.onSizeChanged(w,h,oldW,oldH);
        stop();
        v=0;
        place(target=at(level));
    }
    void open(int index) {
        level=Math.max(0,Math.min(2,index));
        target=at(level);
        if (content!=null && level==0) content.scrollTo(0,0);
        if (getHeight()==0 || !ValueAnimator.areAnimatorsEnabled()) {
            stop(); v=0; place(target);
        } else if (!running) {
            running=true; previous=0;
            choreographer.postFrameCallback(frame);
        }
    }
    private final Choreographer.FrameCallback frame=this::tick;
    private void tick(long time) {
        float t=previous==0 || time<=previous ? 1f/120 : Math.min(0.04f,(time-previous)*1e-9f);
        previous=time;
        float y=getTranslationY();
        while (t>0) {
            float step=Math.min(t,1f/240);
            v+=((target-y)*440-36*v)*step;
            y+=v*step;
            t-=step;
        }
        if (Math.abs(target-y)<.5f && Math.abs(v)<4) {
            running=false; v=0; place(target);
        } else {
            place(y);
            choreographer.postFrameCallback(frame);
        }
    }
    private void stop() { running=false; choreographer.removeFrameCallback(frame); }
    @Override protected void onDetachedFromWindow() {
        stop(); recycle(); super.onDetachedFromWindow();
    }
    private void recycle() { if(history!=null) history.recycle(); history=null; }
    private void track(MotionEvent e) {
        if(history==null) return;
        MotionEvent raw=MotionEvent.obtain(e);
        raw.offsetLocation(0,e.getRawY()-e.getY());
        history.addMovement(raw);
        raw.recycle();
    }
    @Override public boolean onInterceptTouchEvent(android.view.MotionEvent e) {
        if(e.getActionMasked()==MotionEvent.ACTION_DOWN) {
            down=e.getRawY(); from=getTranslationY(); dragging=false;
            eligible=e.getY()<48*density || (content!=null && !content.canScrollVertically(-1));
            recycle();
            if (eligible) {
                history=VelocityTracker.obtain();
                track(e);
                if (running && e.getY()<48*density) { stop(); dragging=true; }
            }
        } else if (eligible && e.getActionMasked()==MotionEvent.ACTION_MOVE) {
            track(e);
            if (Math.abs(e.getRawY()-down)>slop &&
                  (e.getY()<48*density || e.getRawY()>down || from>1)) {
                if (!dragging) { stop(); dragging=true; down=e.getRawY(); from=getTranslationY(); }
            }
        } else if (e.getActionMasked()==MotionEvent.ACTION_UP || e.getActionMasked()==MotionEvent.ACTION_CANCEL) {
            recycle(); eligible=false;
        }
        return dragging;
    }
    @Override public boolean onTouchEvent(MotionEvent e) {
        if(history==null) return true;
        track(e);
        float dy=e.getRawY()-down;
        if(e.getActionMasked()==MotionEvent.ACTION_MOVE && (dragging||Math.abs(dy)>slop)) {
            if(!dragging) { stop(); dragging=true; down=e.getRawY(); from=getTranslationY(); dy=0; }
            float y=from+dy;
            if(y<0) y=-Math.min(24*density,-y*.22f);
            if(y>at(0)) y=at(0)+Math.min(18*density,(y-at(0))*.22f);
            place(y);
        } else if(e.getActionMasked()==MotionEvent.ACTION_UP || e.getActionMasked()==MotionEvent.ACTION_CANCEL) {
            if(dragging) {
                history.computeCurrentVelocity(1000,2600*density);
                v=e.getActionMasked()==MotionEvent.ACTION_CANCEL ? 0 : history.getYVelocity();
                float projected=getTranslationY()+.18f*v;
                int best=0;
                for(int i=1;i<3;i++) if(Math.abs(at(i)-projected)<Math.abs(at(best)-projected)) best=i;
                open(best);
            }
            if (!dragging && e.getActionMasked()==MotionEvent.ACTION_UP && e.getY()<48*density) performClick();
            recycle(); dragging=false; eligible=false;
        }
        return true;
    }
}
