package app.yantu.localmap;

import android.content.*;
import android.content.res.*;
import android.graphics.*;
import android.graphics.drawable.*;
import android.view.*;
import android.widget.*;

class Glass {
    static final int FULL=-1, AUTO=-2;
    static final int INK=0xff152135, GRAY=0xff526176, BLUE=0xff006bea,
            PALE=0xffe4f0ff, SOFT=0x12102349, WHITE=Color.WHITE;
    final Context c;
    final float scale;
    Glass(Context c) { this.c=c; scale=c.getResources().getDisplayMetrics().density; }
    int dp(float n) { return Math.round(scale*n); }
    GradientDrawable pill(int color,float radius) {
        GradientDrawable d=new GradientDrawable();
        d.setColor(color);
        d.setCornerRadius(dp(radius));
        return d;
    }
    void frost(View view,int radius) {
        GradientDrawable d=new GradientDrawable(GradientDrawable.Orientation.TL_BR,
                new int[]{0xfaffffff,0xe9f7faff,0xf4f9fcff});
        d.setCornerRadius(dp(radius)); d.setStroke(Math.max(1,dp(.8f)),0xfaffffff);
        view.setElevation(dp(9)); view.setBackground(d);
    }
    void touch(View v,Runnable click) {
        v.setForeground(new RippleDrawable(ColorStateList.valueOf(0x220073fb),null,pill(WHITE,24)));
        v.setOnClickListener(x->click.run());
        v.setFocusable(true);
    }
    TextView text(String str,float size,int color,boolean bold) {
        TextView t=new TextView(c);
        t.setText(str); t.setTextColor(color); t.setTextSize(size);
        t.setTypeface(Typeface.create("sans-serif",bold?Typeface.BOLD:Typeface.NORMAL));
        t.setLetterSpacing(size>=20?-.025f:size<13?.015f:0);
        t.setGravity(Gravity.CENTER_VERTICAL);
        t.setIncludeFontPadding(false);
        return t;
    }
    LinearLayout stack(boolean horizontal) {
        LinearLayout l=new LinearLayout(c);
        l.setOrientation(horizontal?LinearLayout.HORIZONTAL:LinearLayout.VERTICAL);
        l.setGravity(Gravity.CENTER_VERTICAL); return l;
    }
    LinearLayout.LayoutParams weight() { return new LinearLayout.LayoutParams(0,AUTO,1); }
    View space(int h) { View v=new View(c); v.setMinimumHeight(dp(h)); return v; }
    ImageView icon(int id,int color,int size) {
        ImageView v=new ImageView(c);
        v.setImageResource(id);
        v.setColorFilter(color);
        v.setMinimumWidth(dp(size)); v.setMinimumHeight(dp(size));
        v.setScaleType(ImageView.ScaleType.CENTER);
        return v;
    }
    ImageView tool(int id,String label,int color,Runnable click) {
        ImageView v=icon(id,color,48);
        v.setContentDescription(label); touch(v,click); return v;
    }
    TextView button(String label,boolean primary,Runnable click) {
        TextView t=text(label,16,primary?WHITE:BLUE,true);
        t.setMinimumHeight(dp(50)); t.setGravity(Gravity.CENTER); t.setPadding(dp(8),dp(7),dp(8),dp(7));
        t.setBackground(pill(primary?BLUE:PALE,23)); touch(t,click); return t;
    }
    LinearLayout item(int id,String name,String detail,Runnable click) {
        LinearLayout row=stack(true);
        row.setPadding(dp(4),dp(7),dp(3),dp(7));
        row.setMinimumHeight(dp(60));
        ImageView mark=icon(id,BLUE,38); mark.setBackground(pill(PALE,19));
        row.addView(mark,dp(38),dp(38));
        LinearLayout group=stack(false); group.setPadding(dp(12),0,dp(4),0);
        TextView title=text(name,16,INK,true);
        title.setMaxLines(2); title.setEllipsize(android.text.TextUtils.TruncateAt.END);
        group.addView(title);
        if(detail!=null && !detail.isEmpty()){
            TextView hint=text(detail,13,GRAY,false); hint.setPadding(0,dp(3),0,0);
            hint.setMaxLines(2); hint.setEllipsize(android.text.TextUtils.TruncateAt.END);
            group.addView(hint);
        }
        row.addView(group,weight());
        row.addView(icon(R.drawable.ic_arrow,0xff94a0b3,24));
        touch(row,click); return row;
    }
    TextView hint(String message) {
        TextView t=text(message,14,GRAY,false);
        t.setPadding(dp(6),dp(9),dp(6),dp(10)); t.setLineSpacing(dp(3),1.04f);
        return t;
    }
    FrameLayout.LayoutParams anchor(int width,int height,int gravity,int x,int y) {
        FrameLayout.LayoutParams p=new FrameLayout.LayoutParams(width,height,gravity);
        if((gravity&Gravity.RELATIVE_HORIZONTAL_GRAVITY_MASK)==Gravity.END) p.setMarginEnd(dp(x));
        else p.setMarginStart(dp(x));
        if((gravity&Gravity.VERTICAL_GRAVITY_MASK)==Gravity.BOTTOM) p.bottomMargin=dp(y);
        else p.topMargin=dp(y);
        return p;
    }
}
