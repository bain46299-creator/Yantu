package app.yantu.localmap;

import android.Manifest;
import android.app.Activity;
import android.app.AlertDialog;
import android.content.*;
import android.content.pm.PackageManager;
import android.location.*;
import android.net.Uri;
import android.os.*;
import android.speech.RecognizerIntent;
import android.text.InputType;
import android.view.*;
import android.view.inputmethod.*;
import android.widget.*;

import org.json.*;
import java.io.IOException;
import java.util.*;
import java.util.concurrent.*;
import java.util.function.Consumer;

import static app.yantu.localmap.Travel.*;
import static app.yantu.localmap.Glass.*;
import static app.yantu.localmap.R.drawable.*;

public class MainActivity extends Activity implements Atlas.Delegate, LocationListener {
    private final Handler main=new Handler(Looper.getMainLooper());
    private final ExecutorService executor=Executors.newFixedThreadPool(2);
    private Future<?> pending;
    private Runnable pendingTimeout;
    private int revision;
    private Glass ui;
    private Sheet sheet;
    private FrameLayout overlay;
    private LinearLayout tools, body;
    private TextView status, credits, accuracy, tilt;
    private ScrollView scroll;
    private EditText input;
    private SharedPreferences prefs;
    private Atlas atlas;
    private Region region;
    private Place custom, end;
    private Location fix;
    private LocationManager gps;
    private boolean followOnce, watch, choosingStart, editing;
    private Mode mode=Mode.CAR;
    private int visibleHeight;
    private Services.Trip shown;
    private Guidance guidance;
    private TextView cue, remaining;
    private final Runnable refreshFix=()->updateGuidance();
    private final Runnable noFix=()->{
        if(followOnce) {
            followOnce=false;
            toast("暂时无法定位，请检查定位服务，或长按地图选择起点");
            accuracy.setText("重试定位");
        }
    };
    private int dp(float n) { return ui.dp(n); }
    private void toast(String text) { Toast.makeText(this,text,Toast.LENGTH_SHORT).show(); }
    Atlas newAtlas() { return new Atlas(); }

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        ui=new Glass(this);
        prefs=getSharedPreferences("places",MODE_PRIVATE);
        gps=(LocationManager)getSystemService(LOCATION_SERVICE);
        try { region=new Region(getAssets().open("ServiceAreas.inc")); }
        catch(IOException e) { throw new IllegalStateException("Missing bundled region file",e); }
        if(state!=null) {
            custom=restore(state,"start"); end=restore(state,"end");
            try { mode=Mode.valueOf(state.getString("mode","CAR")); }
            catch(IllegalArgumentException ignored) { mode=Mode.CAR; }
            watch=state.getBoolean("watch");
        }
        FrameLayout root=new FrameLayout(this);
        if(Build.VERSION.SDK_INT>=30) getWindow().setDecorFitsSystemWindows(false);
        root.setSystemUiVisibility(View.SYSTEM_UI_FLAG_LAYOUT_STABLE|View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                |View.SYSTEM_UI_FLAG_LIGHT_STATUS_BAR|View.SYSTEM_UI_FLAG_LIGHT_NAVIGATION_BAR);
        overlay=new FrameLayout(this);
        atlas=newAtlas();
        root.addView(atlas.create(this,state,this),FULL,FULL);
        root.addView(overlay,FULL,FULL);
        overlay.setOnApplyWindowInsetsListener((v,insets)->{
            if(Build.VERSION.SDK_INT>=30) {
                android.graphics.Insets bars=insets.getInsets(
                        WindowInsets.Type.systemBars()|WindowInsets.Type.displayCutout());
                int bottom=Math.max(bars.bottom,insets.getInsets(WindowInsets.Type.ime()).bottom);
                overlay.setPadding(bars.left,bars.top,bars.right,bottom);
            } else {
                overlay.setPadding(insets.getSystemWindowInsetLeft(),insets.getSystemWindowInsetTop(),
                        insets.getSystemWindowInsetRight(),insets.getSystemWindowInsetBottom());
            }
            return insets;
        });
        buildChrome();
        sheet=new Sheet(this,this::moved);
        ui.frost(sheet,32);
        int width=Math.min(dp(480),getResources().getDisplayMetrics().widthPixels-dp(20));
        FrameLayout.LayoutParams lp=ui.anchor(width,FULL,Gravity.BOTTOM|Gravity.CENTER_HORIZONTAL,0,9);
        lp.topMargin=dp(60); lp.leftMargin=lp.rightMargin=dp(10);
        overlay.addView(sheet,lp);
        overlay.addOnLayoutChangeListener((v,l,t,r,b,ol,ot,or,ob)->{
            int h=v.getHeight()-v.getPaddingTop()-v.getPaddingBottom();
            int w=v.getWidth()-v.getPaddingLeft()-v.getPaddingRight();
            int usable=Math.max(1,Math.min(dp(650),h-dp(69)));
            int maxWidth=Math.max(1,Math.min(dp(480),w-dp(20)));
            if(lp.height!=usable || lp.width!=maxWidth) {
                lp.height=usable; lp.width=maxWidth;
                sheet.post(()->sheet.setLayoutParams(lp));
            }
            moved(visibleHeight);
        });
        setContentView(root);
        if(end==null) home(false); else route();
    }

    private void buildChrome() {
        accuracy=ui.text("定位",14,INK,true);
        accuracy.setPadding(dp(17),0,dp(17),0);
        ui.frost(accuracy,24); ui.touch(accuracy,this::locate);
        accuracy.setVisibility(View.GONE);
        overlay.addView(accuracy,ui.anchor(AUTO,dp(46),Gravity.START|Gravity.TOP,15,10));
        View north=ui.tool(ic_north,"朝北",0xffef3951,()->atlas.north());
        ui.frost(north,24);
        overlay.addView(north,ui.anchor(dp(48),dp(48),Gravity.END|Gravity.TOP,15,10));
        status=ui.text("地图未能加载，轻点重试",14,INK,true);
        status.setPadding(dp(14),0,dp(14),0); ui.frost(status,23); status.setVisibility(View.GONE);
        ui.touch(status,()->{status.setVisibility(View.GONE);atlas.reload();});
        overlay.addView(status,ui.anchor(AUTO,dp(46),Gravity.CENTER_HORIZONTAL|Gravity.TOP,0,67));

        tools=ui.stack(false);
        LinearLayout view=ui.stack(false), options=ui.stack(false);
        ui.frost(view,26); ui.frost(options,26);
        tilt=ui.text("3D",18,INK,true); tilt.setGravity(Gravity.CENTER);
        ui.touch(tilt,()->tilt.setText(atlas.tilt()?"2D":"3D"));
        view.addView(tilt,dp(50),dp(50));
        view.addView(ui.tool(ic_street,"在 Google 地图查看街景",BLUE,()->{
            Place p=atlas.center();
            if(p!=null) confirmStreet(p);
        }),dp(50),dp(50));
        options.addView(ui.tool(ic_stack,"地图选项",INK,this::layers),dp(50),dp(50));
        options.addView(ui.tool(ic_locate,"定位到我的位置",BLUE,this::locate),dp(50),dp(50));
        tools.addView(view); tools.addView(ui.space(12)); tools.addView(options);
        overlay.addView(tools,ui.anchor(dp(50),AUTO,Gravity.BOTTOM|Gravity.END,15,25));
        credits=ui.text("© OpenStreetMap · OpenFreeMap · OpenMapTiles",10,INK,true);
        credits.setBackground(ui.pill(0xeeffffff,10));
        credits.setPadding(dp(7),dp(4),dp(7),dp(4));
        ui.touch(credits,this::about);
        overlay.addView(credits,ui.anchor(AUTO,AUTO,Gravity.BOTTOM|Gravity.START,13,18));
    }
    private void moved(int height) {
        visibleHeight=height;
        if(tools==null) return;
        tools.setTranslationY(-height); credits.setTranslationY(-height);
        int free=overlay.getHeight()-overlay.getPaddingTop()-overlay.getPaddingBottom()-height;
        tools.setVisibility(free>=dp(300)?View.VISIBLE:View.INVISIBLE);
        // setMaxWidth requests layout even for equal values. Never trigger a layout loop
        // while the sheet moves or the keyboard changes the available viewport.
        int availW=overlay.getWidth()-overlay.getPaddingLeft()-overlay.getPaddingRight();
        int maxWidth=Math.max(dp(100),availW-dp(free>=dp(300)?92:26));
        if(credits.getMaxWidth()!=maxWidth) credits.setMaxWidth(maxWidth);
    }
    @Override public void loaded(boolean ok) {
        if(status!=null) status.setVisibility(ok?View.GONE:View.VISIBLE);
    }
    @Override public void tilted(boolean is3d) {
        if(tilt!=null) tilt.setText(is3d?"2D":"3D");
    }
    @Override public void mapPressed() {
        if(editing) { hideKeyboard(); sheet.open(0); }
        else sheet.open(sheet.level()==0?1:0);
    }
    @Override public void choose(Place p) {
        if(guidance!=null) { toast("请先结束引导"); return; }
        if(choosingStart && end!=null) custom=p;
        else { end=p; remember("history",p,true); }
        choosingStart=false;
        atlas.focus(p); route();
    }
    private void panel(View header,int height,int level) {
        stopGuidance();
        cancelRequest(); hideKeyboard(); input=null;
        sheet.removeAllViews();
        sheet.setPadding(dp(13),0,dp(13),dp(10));
        FrameLayout drag=new FrameLayout(this);
        View handle=new View(this);
        handle.setBackground(ui.pill(0x560e1c34,3));
        drag.addView(handle,ui.anchor(dp(48),dp(5),Gravity.CENTER,0,0));
        drag.setContentDescription("调整面板高度");
        ui.touch(drag,()->sheet.open(sheet.level()==0?1:sheet.level()==1?2:0));
        sheet.addView(drag,FULL,dp(21));
        sheet.addView(header,FULL,AUTO);
        scroll=new ScrollView(this); scroll.setVerticalScrollBarEnabled(false);
        body=ui.stack(false); body.setPadding(dp(5),dp(10),dp(5),dp(28));
        scroll.addView(body,FULL,AUTO);
        sheet.addView(scroll,new LinearLayout.LayoutParams(FULL,0,1));
        sheet.configure(scroll,dp(86),dp(height),level);
    }
    private LinearLayout title(String label,Runnable close) {
        LinearLayout row=ui.stack(true);
        TextView t=ui.text(label,22,INK,true); t.setPadding(dp(9),0,0,0);
        row.addView(t,ui.weight());
        row.addView(ui.tool(ic_close,"关闭",INK,close));
        return row;
    }
    private void home(boolean expanded) {
        editing=false; choosingStart=false; end=null; custom=null; shown=null;
        atlas.draw(null,null,null);
        LinearLayout head=ui.stack(true), bar=ui.stack(true);
        bar.setBackground(ui.pill(SOFT,26));
        bar.addView(ui.icon(ic_search,INK,44));
        bar.addView(ui.text("搜索地点或地址",17,GRAY,false),ui.weight());
        ui.touch(bar,()->search(false));
        bar.addView(ui.tool(ic_mic,"语音搜索",INK,()->voice(false)));
        head.addView(bar,ui.weight());
        ImageView profile=ui.tool(ic_person,"我的地点与设置",BLUE,this::account);
        profile.setBackground(ui.pill(PALE,24));
        head.addView(profile);
        List<Place> history=saved("history"), saved=saved("saved");
        panel(head,history.isEmpty()&&saved.isEmpty()?244:308,expanded?2:1);
        if(!saved.isEmpty()) listPlaces("我的收藏",saved,ic_heart);
        if(!history.isEmpty()) listPlaces("最近查看",history,ic_recent);
        if(history.isEmpty()&&saved.isEmpty()){
            body.addView(ui.item(ic_locate,"我的位置","查看附近的街道和地点",this::locate));
            body.addView(ui.item(ic_pin,"地图选点","长按任意位置，或选取地图中心",()->centerPin()));
        }
    }
    private void centerPin() { Place p=atlas.center(); if(p!=null) choose(p); }
    private void listPlaces(String title,List<Place> list,int id) {
        TextView t=ui.text(title,18,INK,true); t.setPadding(dp(6),dp(9),0,dp(5));
        body.addView(t);
        for(Place p:list) body.addView(placeRow(p,id));
    }
    private View placeRow(Place p,int id) {
        String[] split=p.name.split("[,，]",2);
        return ui.item(id,split[0],split.length>1?split[1].trim():p.pair(),()->choose(p));
    }
    private void search(boolean start) {
        editing=true; choosingStart=start;
        LinearLayout head=ui.stack(true), box=ui.stack(true);
        box.setBackground(ui.pill(SOFT,24));
        box.addView(ui.icon(ic_search,INK,42));
        EditText field=new EditText(this); field.setId(R.id.search_field);
        field.setSingleLine(true); field.setHint(start?"选择出发地":"搜索地点或地址");
        field.setTextSize(17); field.setBackground(null);
        field.setTextColor(INK); field.setHintTextColor(GRAY);
        field.setInputType(InputType.TYPE_CLASS_TEXT);
        field.setImeOptions(EditorInfo.IME_ACTION_SEARCH);
        field.setOnEditorActionListener((v,action,event)->{
            if(event!=null) {
                if(event.getKeyCode()!=KeyEvent.KEYCODE_ENTER) return false;
                if(event.getAction()!=KeyEvent.ACTION_UP) return true;
                submit(); return true;
            }
            if(action==EditorInfo.IME_ACTION_SEARCH) { submit(); return true; }
            return false;
        });
        box.addView(field,ui.weight());
        box.addView(ui.tool(ic_mic,"语音搜索",INK,()->voice(start)));
        head.addView(box,ui.weight());
        head.addView(ui.tool(ic_close,"取消搜索",INK,this::cancelSearch));
        panel(head,300,2);
        input=field;
        if(start) body.addView(ui.item(ic_locate,"我的位置","由导航应用确定起点",()->{ custom=null; route(); }));
        body.addView(ui.item(ic_pin,"在地图上选择","长按地图确定"+(start?"起点":"目的地"),()->{
            hideKeyboard(); sheet.open(0);
        }));
        List<Place> history=saved("history");
        if(!history.isEmpty()) listPlaces("最近查看",history,ic_recent);
        body.addView(ui.hint("仅在提交搜索后向 OpenStreetMap 的 Nominatim 发送关键词。也可以输入纬度和经度。"));
        field.requestFocus();
        field.post(()->{if(editing && input==field) {field.requestFocus(); keyboard().showSoftInput(field,InputMethodManager.SHOW_IMPLICIT);}});
    }
    List<Place> lookup(String q) throws Exception { return Services.search(q); }
    void submit() {
        if(!editing || input==null) return;
        String query=input.getText().toString().trim();
        if(query.isEmpty()){ toast("请输入地点或地址"); return; }
        hideKeyboard(); sheet.open(1); body.removeAllViews();
        body.addView(ui.hint("正在搜索…"));
        perform(()->lookup(query),results->{
            body.removeAllViews();
            if(results.isEmpty()) body.addView(ui.hint("没有找到结果，请尝试加上城市名。"));
            else listPlaces("搜索结果",results,ic_pin);
            extraSearch(query);
        },()->{
            body.removeAllViews();
            body.addView(ui.hint("无法连接搜索服务，请检查网络或直接长按地图选点。"));
            body.addView(ui.button("重新搜索",false,this::submit));
            extraSearch(query);
        });
    }
    private void extraSearch(String query) {
        body.addView(ui.space(9));
        body.addView(ui.button("在高德地图搜索",false,()->
                open("https://uri.amap.com/search?keyword="+encode(query)+"&src=Yantu&callnative=1",false)));
    }
    private void cancelSearch(){ if(end!=null) route(); else home(false); }
    private InputMethodManager keyboard(){ return (InputMethodManager)getSystemService(INPUT_METHOD_SERVICE); }
    private void hideKeyboard(){
        if(input!=null) keyboard().hideSoftInputFromWindow(input.getWindowToken(),0);
    }
    private void voice(boolean start) {
        if(!editing) search(start);
        try {
            startActivityForResult(new Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH)
                    .putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL,RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
                    .putExtra(RecognizerIntent.EXTRA_PROMPT,"说出地点或地址"),7);
        } catch(ActivityNotFoundException | SecurityException unavailable) { toast("请使用键盘输入地点"); }
    }
    @Override protected void onActivityResult(int request,int result,Intent data) {
        super.onActivityResult(request,result,data);
        if(request==7 && result==RESULT_OK && data!=null && editing && input!=null) {
            ArrayList<String> words=data.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS);
            if(words!=null && !words.isEmpty()) { input.setText(words.get(0)); submit(); }
        }
    }
    private void cancelRequest() {
        revision++;
        if(pendingTimeout!=null) { main.removeCallbacks(pendingTimeout); pendingTimeout=null; }
        if(pending!=null) { pending.cancel(true); pending=null; }
    }
    private <T> void perform(Callable<T> work,Consumer<T> success,Runnable failure) {
        cancelRequest();
        int current=revision;
        Runnable timeout=()->{if(revision==current && !isFinishing() && !isDestroyed()){ cancelRequest(); failure.run(); }};
        pendingTimeout=timeout;
        main.postDelayed(timeout,18000);
        pending=executor.submit(()->{
            try {
                T result=work.call();
                main.post(()->{
                    if(revision==current && !isFinishing() && !isDestroyed()) {
                        main.removeCallbacks(timeout); pendingTimeout=null; success.accept(result);
                    }
                });
            } catch(Exception e) {
                main.post(()->{
                    if(revision==current && !isFinishing() && !isDestroyed()) {
                        main.removeCallbacks(timeout); pendingTimeout=null; failure.run();
                    }
                });
            }
        });
    }

    private void route() {
        editing=false; choosingStart=false; shown=null;
        atlas.draw(custom,end,null);
        LinearLayout row=ui.stack(true);
        row.addView(ui.tool(ic_share,"分享目的地",BLUE,()->{
            Intent intent=new Intent(Intent.ACTION_SEND).setType("text/plain")
                    .putExtra(Intent.EXTRA_TEXT,end.name+"\n"+share(end));
            try { startActivity(Intent.createChooser(intent,"分享地点")); }
            catch(ActivityNotFoundException | SecurityException e) { toast("没有可用的分享应用"); }
        }));
        TextView label=ui.text("路线",19,INK,true); label.setGravity(Gravity.CENTER);
        row.addView(label,ui.weight());
        row.addView(ui.tool(ic_close,"关闭路线",INK,()->home(false)));
        panel(row,430,1);
        LinearLayout modes=ui.stack(true); modes.setBackground(ui.pill(SOFT,24));
        modes.setPadding(dp(3),dp(3),dp(3),dp(3));
        int[] images={ic_car,ic_walk,ic_bus,ic_bike,ic_ebike};
        for(Mode type:Mode.values()){
            boolean selected=mode==type;
            LinearLayout tab=ui.stack(false);
            tab.setGravity(Gravity.CENTER); tab.setPadding(0,dp(3),0,dp(3));
            tab.addView(ui.icon(images[type.ordinal()],selected?BLUE:INK,26));
            TextView name=ui.text(type.label,12,selected?BLUE:INK,true);
            name.setGravity(Gravity.CENTER);
            tab.addView(name);
            if(selected) tab.setBackground(ui.pill(WHITE,21));
            tab.setSelected(selected); tab.setContentDescription(type.label);
            ui.touch(tab,()->{if(mode!=type){ mode=type; route(); }});
            modes.addView(tab,ui.weight());
        }
        body.addView(modes); body.addView(ui.space(7));
        LinearLayout pins=ui.stack(false); pins.setBackground(ui.pill(SOFT,22));
        pins.addView(ui.item(ic_locate,custom==null?"我的位置":custom.name,null,()->search(true)));
        pins.addView(ui.item(ic_pin,end.name,null,()->search(false)));
        body.addView(pins);
        if(custom!=null) {
            body.addView(ui.space(7));
            body.addView(ui.button("交换起点和终点",false,()->{
                Place swapped=custom; custom=end; end=swapped; atlas.focus(end); route();
            }));
        }
        body.addView(ui.space(10));
        boolean local=region.domestic(custom,end);
        String url=external(region,custom,end,mode,false);
        if(url==null) {
            body.addView(ui.hint("电瓶车专用导航仅支持中国大陆境内行程。请选择当地起点和终点。"));
        } else {
            boolean ride=mode==Mode.EBIKE && custom==null;
            String action=ride?"电瓶车出发 · 高德地图":local?"在高德地图规划"+mode.label+"路线":"在 Google 地图查看路线";
            body.addView(ui.button(action,true,()->{
                if(ride) openAmapRoute(external(region,null,end,mode,true),url,true);
                else if(local) openAmapRoute(null,url,false);
                else open(url,false);
            }));
            if(ride) {
                body.addView(ui.space(7));
                body.addView(ui.button("先在高德查看电瓶车路线",false,()->openAmapRoute(null,url,false)));
            }
        }
        if(mode.costing!=null) {
            body.addView(ui.space(7));
            body.addView(ui.button("在沿途预览路线",false,this::preview));
        }
        LinearLayout actions=ui.stack(true);
        boolean saved=contains(end);
        actions.addView(ui.item(ic_heart,saved?"取消收藏":"收藏",null,()->{
            remember("saved",end,!saved); route();
        }),ui.weight());
        actions.addView(ui.item(ic_street,"街景",null,()->confirmStreet(end)),ui.weight());
        body.addView(actions);
        if(mode.costing!=null) body.addView(ui.hint("预览会将起终点发送至 Valhalla。数据来自 OpenStreetMap，请以实际交通标志为准。"));
    }
    static String formatDuration(int minutes) {
        int m=Math.max(1,minutes);
        if(m>=60) return m%60==0 ? (m/60)+" 小时" : (m/60)+" 小时 "+(m%60)+" 分钟";
        return m+" 分钟";
    }
    private void preview() {
        Place from=custom!=null?custom:current();
        if(from==null) {
            new AlertDialog.Builder(this).setTitle("选择出发地")
                .setItems(new String[]{"定位到我的位置","选择其他起点"},(d,i)->{
                    if(i==0) locate(); else search(true);
                }).show(); return;
        }
        if(from.distance(end)>4000) {
            toast("距离较远，请选择目的地附近的起点"); search(true); return;
        }
        if(from.distance(end)<.01) { toast("起终点太近，请换一个地点"); return; }
        Place target=end; Mode kind=mode;
        body.removeAllViews();
        body.addView(ui.hint("正在规划"+kind.label+"路线…"));
        body.addView(ui.button("取消",false,this::route));
        sheet.open(1);
        perform(()->Services.preview(from,target,kind),trip->{
            shown=trip; atlas.draw(from,target,trip);
            body.removeAllViews();
            body.addView(ui.text(formatDuration(trip.minutes)+"  ·  "+Guidance.distance(trip.km*1000),22,INK,true));
            body.addView(ui.hint(kind.label+"预览 · OpenStreetMap / Valhalla"));
            boolean guide=custom==null && (kind==Mode.WALK || kind==Mode.BIKE) && trip.canGuide;
            if(guide) {
                body.addView(ui.button("开始前台引导",true,this::guide));
                body.addView(ui.space(8));
            }
            body.addView(ui.button("返回路线选项",false,this::route));
            for(String step:trip.steps) body.addView(ui.hint(step));
            scroll.scrollTo(0,0); sheet.configure(scroll,dp(86),dp(guide?306:242),1);
            atlas.fit(dp(guide?320:256));
        },()->{route(); toast("暂时无法预览，可改用外部地图规划");});
    }
    private void guide() {
        if(shown==null || !shown.canGuide) return;
        if(!permitted() || current()==null) { locate(); return; }
        panel(title(mode.label+"引导",this::route),290,1);
        guidance=new Guidance(shown);
        cue=ui.text("",20,INK,true);
        remaining=ui.hint("");
        body.addView(cue); body.addView(remaining);
        TextView finish=ui.button("结束引导",true,this::route);
        finish.setBackground(ui.pill(0xffdc2943,23)); body.addView(finish);
        body.addView(ui.hint("仅在前台更新，请留意实际道路和交通标志。"));
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        updateGuidance();
    }
    private void updateGuidance() {
        if(guidance==null) return;
        main.removeCallbacks(refreshFix);
        Place here=current();
        Guidance.Cue next=guidance.update(here,fix==null?0:fix.getAccuracy(),fix==null?0:age(fix));
        cue.setText(next.title); remaining.setText(next.detail);
        if(here!=null && next.instruction>=0) atlas.follow(here);
        if(here!=null && age(fix)<=12000) main.postDelayed(refreshFix,Math.max(100,12050-age(fix)));
    }
    private void stopGuidance(){
        if(guidance==null) return;
        main.removeCallbacks(refreshFix);
        guidance=null;
        getWindow().clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
    }
    private boolean open(String uri,boolean silent) {
        if(uri==null) return false;
        Intent intent=new Intent(Intent.ACTION_VIEW,Uri.parse(uri));
        boolean amap=uri.startsWith("amapuri:");
        if(amap) intent.setPackage("com.autonavi.minimap");
        try { startActivity(intent); return true; }
        catch(ActivityNotFoundException | SecurityException e) {
            if(!silent) toast(amap?"请先安装或更新高德地图":"请安装可打开链接的浏览器或地图应用");
            return false;
        }
    }
    private void openAmapRoute(String primary, String planUrl, boolean ride) {
        if(ride && open(primary,true)) return;
        if(open(planUrl,true)) return;
        if(end==null) return;
        boolean ebike=ride || mode==Mode.EBIKE;
        AlertDialog.Builder b=new AlertDialog.Builder(this)
            .setTitle("未能打开高德地图")
            .setMessage("本机未安装高德地图，或当前版本不支持直接打开。你可以改用以下方式：")
            .setPositiveButton("高德网页版",(d,i)->open(amapWeb(custom,end,mode),false))
            .setNegativeButton("取消",null);
        if(ebike) b.setNeutralButton("改用骑行预览",(d,i)->{
            mode=Mode.BIKE;
            route();
            toast("已切换为沿途骑行模式，请留意电动车限行路段");
        });
        b.show();
    }
    private void confirmStreet(Place p) {
        if(region.local(p)) {
            String[] items={"百度地图 · 全景与位置","高德地图 · 查看位置","Google 地图 · 街景"};
            new AlertDialog.Builder(this).setTitle("查看街景")
                .setItems(items,(d,i)->{
                    if(i==0) open(chinaStreet(p,true),false);
                    else if(i==1) open(chinaStreet(p,false),false);
                    else open(street(p),false);
                }).setNegativeButton("取消",null).show();
            return;
        }
        new AlertDialog.Builder(this).setTitle("街景").setMessage("将在 Google 地图打开此处坐标。部分道路没有街景影像。")
            .setPositiveButton("继续",(d,i)->open(street(p),false)).setNegativeButton("取消",null).show();
    }
    private void layers() {
        Place center=atlas.center();
        if(center==null) return;
        String[] items={"标准地图 · 重新加载","切换 2D / 3D","在 Google 地图查看卫星影像","标记地图中心","地图来源与隐私"};
        new AlertDialog.Builder(this).setTitle("地图").setItems(items,(d,i)->{
            switch(i) {
                case 0: atlas.reload(); break;
                case 1: tilt.performClick(); break;
                case 2: open("https://www.google.com/maps/@?api=1&map_action=map&basemap=satellite&zoom=16&center="+center.pair(),false); break;
                case 3: centerPin(); break;
                case 4: about(); break;
            }
        }).setNegativeButton("取消",null).show();
    }
    private void about() {
        new AlertDialog.Builder(this).setTitle("沿途地图 2.5")
            .setMessage("© OpenStreetMap 贡献者 · OpenFreeMap · OpenMapTiles\nMapLibre Native · Natural Earth\n\n"
                +"在线地图按视野请求图块。手动搜索会向 Nominatim 发送关键词，预览路线会向 Valhalla 发送起终点。"
                +"打开外部地图会将所选地点交给对应服务。语音由设备上的识别服务处理。\n\n"
                +"仅在使用应用时定位。收藏和最近查看保存在本机。请以实际道路标志为准。")
            .setPositiveButton("了解",(d,i)->{})
            .setNeutralButton("数据许可",(d,i)->open("https://www.openstreetmap.org/copyright",false))
            .setNegativeButton("软件许可",(d,i)->license()).show();
    }
    private void license(){
        try (Scanner in=new Scanner(getAssets().open("MapLibre-LICENSE.txt"),"UTF-8")) {
            in.useDelimiter("\\A");
            new AlertDialog.Builder(this).setTitle("MapLibre Native").setMessage(in.hasNext()?in.next():"")
                .setPositiveButton("关闭",null).show();
        } catch(IOException e){ toast("无法载入许可"); }
    }
    private void account(){
        String[] items={"我的收藏","清除最近查看","定位权限","地图来源与隐私"};
        new AlertDialog.Builder(this).setTitle("我的地点").setItems(items,(d,i)->{
            switch(i) {
                case 0:
                    if(saved("saved").isEmpty()) toast("选中地点后可在路线面板收藏"); else home(true);
                    break;
                case 1: new AlertDialog.Builder(this).setTitle("清除最近查看？").setMessage("收藏将会保留。")
                        .setPositiveButton("清除",(a,b)->{prefs.edit().remove("history").apply(); home(false);})
                        .setNegativeButton("取消",null).show(); break;
                case 2:
                    try {
                        startActivity(new Intent(android.provider.Settings.ACTION_APPLICATION_DETAILS_SETTINGS,Uri.parse("package:"+getPackageName())));
                    } catch(ActivityNotFoundException | SecurityException e) { toast("无法打开系统设置"); }
                    break;
                case 3: about(); break;
            }
        }).setNegativeButton("完成",null).show();
    }
    private List<Place> saved(String key) {
        List<Place> items=new ArrayList<>();
        try {
            JSONArray a=new JSONArray(prefs.getString(key,"[]"));
            for(int i=0;i<a.length();i++) {
                try { items.add(Services.place(a.getJSONObject(i))); }
                catch(JSONException | IllegalArgumentException ignored) {}
            }
        } catch(JSONException ignored) {}
        return items;
    }
    private boolean contains(Place p) {
        for(Place item:saved("saved")) if(item.pair().equals(p.pair())) return true;
        return false;
    }
    private void remember(String key,Place p,boolean add) {
        List<Place> list=saved(key);
        list.removeIf(item->item.pair().equals(p.pair()));
        if(add) list.add(0,p);
        JSONArray json=new JSONArray();
        try {
            for(Place item:list) {
                if(key.equals("history") && json.length()>=15) break;
                json.put(Services.point(item).put("name",item.name));
            }
            prefs.edit().putString(key,json.toString()).apply();
        } catch(JSONException ignored) {}
    }
    private boolean permitted(){
        return checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION)==PackageManager.PERMISSION_GRANTED ||
                checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION)==PackageManager.PERMISSION_GRANTED;
    }
    private void locate(){
        if(!permitted()){
            requestPermissions(new String[]{Manifest.permission.ACCESS_COARSE_LOCATION,
                    Manifest.permission.ACCESS_FINE_LOCATION},5); return;
        }
        watch=true; followOnce=true;
        accuracy.setVisibility(View.VISIBLE); accuracy.setText("定位中…");
        if(sheet.level()==2) sheet.open(0);
        boolean active=observe();
        main.removeCallbacks(noFix);
        if(!active) {
            followOnce=false;
            accuracy.setText("重试定位");
            toast("系统定位开关未开启，请在系统设置中打开定位");
        } else if(followOnce) main.postDelayed(noFix,14000);
    }
    @Override public void onRequestPermissionsResult(int code,String[] permissions,int[] results) {
        super.onRequestPermissionsResult(code,permissions,results);
        if(code==5) {
            if(permitted()) locate();
            else toast("定位未授权，仍可长按地图选择地点");
        }
    }
    private static boolean acceptable(Location l) {
        if(l==null || !l.hasAccuracy() || !(l.getAccuracy()>0 && l.getAccuracy()<3000)) return false;
        long ms=age(l);
        return ms<=45000 && ms>=-5000 && valid(l.getLatitude(),l.getLongitude());
    }
    private static boolean better(Location a,Location b) {
        long dt=(a.getElapsedRealtimeNanos()-b.getElapsedRealtimeNanos())/1000000L;
        if(dt>10000) return true;
        if(dt<-10000) return false;
        return a.getAccuracy()<b.getAccuracy();
    }
    @SuppressWarnings("MissingPermission")
    private boolean observe() {
        if(gps==null || !permitted()) return false;
        gps.removeUpdates(this);
        List<String> providers=new ArrayList<>();
        if(Build.VERSION.SDK_INT>=31) providers.add(LocationManager.FUSED_PROVIDER);
        providers.add(LocationManager.GPS_PROVIDER);
        providers.add(LocationManager.NETWORK_PROVIDER);
        boolean registered=false;
        Location best=null;
        for(String provider:providers) {
            try {
                if(!gps.isProviderEnabled(provider)) continue;
                gps.requestLocationUpdates(provider,1500,2,this);
                registered=true;
                Location last=gps.getLastKnownLocation(provider);
                if(acceptable(last) && (best==null || better(last,best))) best=last;
            } catch(SecurityException | IllegalArgumentException ignored) {}
        }
        if(best!=null) onLocationChanged(best);
        return registered;
    }
    private static long age(Location l) { return (SystemClock.elapsedRealtimeNanos()-l.getElapsedRealtimeNanos())/1000000; }
    private Place current(){
        if(!permitted() || fix==null || age(fix)>90000 || fix.getAccuracy()>200 || !valid(fix.getLatitude(),fix.getLongitude())) return null;
        return new Place("我的位置",fix.getLatitude(),fix.getLongitude());
    }
    @Override public void onLocationChanged(Location l) {
        if(!acceptable(l)) return;
        if(fix!=null && l.getElapsedRealtimeNanos()<=fix.getElapsedRealtimeNanos() && l.getAccuracy()>=fix.getAccuracy()) return;
        if(fix!=null && age(fix)<12000 && l.getAccuracy()>fix.getAccuracy()*2 && !followOnce) return;
        fix=l;
        Place p=new Place("我的位置",l.getLatitude(),l.getLongitude());
        atlas.location(p); updateGuidance();
        accuracy.setVisibility(View.VISIBLE); accuracy.setText(getString(R.string.accuracy,Math.round(l.getAccuracy())));
        if(followOnce) { atlas.focus(p); if(l.getAccuracy()<=100){ followOnce=false; main.removeCallbacks(noFix); } }
    }
    @Override public void onProviderEnabled(String provider){}
    @Override public void onProviderDisabled(String provider){}
    @Override public void onStatusChanged(String p,int status,Bundle extras){}
    @Override public void onBackPressed(){
        if(editing) cancelSearch();
        else if(shown!=null) route();
        else if(end!=null) home(false);
        else if(sheet.level()==2) sheet.open(1);
        else super.onBackPressed();
    }
    private void save(Bundle out,String key,Place p) {
        if(p==null) return;
        out.putString(key,p.name); out.putDouble(key+"Lat",p.lat); out.putDouble(key+"Lon",p.lon);
    }
    private Place restore(Bundle in,String key) {
        if(!in.containsKey(key)) return null;
        double lat=in.getDouble(key+"Lat",Double.NaN), lon=in.getDouble(key+"Lon",Double.NaN);
        return valid(lat,lon)?new Place(in.getString(key),lat,lon):null;
    }
    @Override protected void onSaveInstanceState(Bundle b){
        super.onSaveInstanceState(b); atlas.save(b); save(b,"start",custom); save(b,"end",end);
        b.putString("mode",mode.name()); b.putBoolean("watch",watch);
    }
    @Override protected void onStart(){ super.onStart(); atlas.start(); }
    @Override protected void onResume(){ super.onResume(); atlas.resume(); if(watch && permitted()) observe(); updateGuidance(); }
    @Override protected void onPause(){
        if(gps!=null) gps.removeUpdates(this);
        main.removeCallbacks(noFix); followOnce=false;
        main.removeCallbacks(refreshFix); atlas.pause(); super.onPause();
    }
    @Override protected void onStop(){ atlas.stop(); super.onStop(); }
    @Override public void onLowMemory(){ super.onLowMemory(); atlas.memory(); }
    @Override protected void onDestroy(){
        cancelRequest(); main.removeCallbacksAndMessages(null);
        executor.shutdownNow(); atlas.close(); super.onDestroy();
    }
}
