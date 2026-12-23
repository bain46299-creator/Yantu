package app.yantu.localmap;

import android.content.*;
import java.util.concurrent.*;
import java.util.*;
import android.view.*;
import android.os.Bundle;
import android.widget.*;
import org.junit.*;
import org.junit.runner.RunWith;
import org.robolectric.*;
import org.robolectric.android.controller.ActivityController;
import org.robolectric.annotation.Config;
import static org.junit.Assert.*;
import static org.robolectric.Shadows.shadowOf;
import static app.yantu.localmap.Travel.Place;

/** Exercise the real panels and intent dispatch without loading the GLES engine or sending GPS data. */
@RunWith(RobolectricTestRunner.class)
@Config(sdk=35, qualifiers="w360dp-h800dp-xxhdpi")
public class ActivityTest {
    static final Place SH=new Place("上海人民广场",31.23,121.47);
    public static class TestActivity extends MainActivity {
        final CountDownLatch started=new CountDownLatch(1), cancelled=new CountDownLatch(1);
        @Override List<Place> lookup(String q) throws Exception {
            started.countDown();
            try { cancelled.await(5,TimeUnit.SECONDS); }
            catch(InterruptedException e) { cancelled.countDown(); }
            return Collections.singletonList(new Place("过期结果",31,121));
        }
        @Override Atlas newAtlas() {
            return new Atlas() {
                @Override View create(Context c, Bundle b, Delegate d) { return new View(c); }
                @Override Place center() { return SH; }
            };
        }
    }
    private ActivityController<TestActivity> controller;
    private TestActivity screen;
    @Before public void launch() {
        controller=Robolectric.buildActivity(TestActivity.class).setup();
        screen=controller.get();
        shadowOf(android.os.Looper.getMainLooper()).idle();
    }
    @After public void close() { controller.pause().stop().destroy(); }
    private View find(View current,String label) {
        if(label.contentEquals(String.valueOf(current.getContentDescription()))
            || (current instanceof TextView && label.contentEquals(((TextView)current).getText()))) return current;
        if(current instanceof ViewGroup) {
            ViewGroup group=(ViewGroup)current;
            for(int i=0;i<group.getChildCount();i++){
                View v=find(group.getChildAt(i),label);
                if(v!=null) return v;
            }
        }
        return null;
    }
    private View find(String label){ return find(screen.getWindow().getDecorView(),label); }
    private void click(String label){
        View v=find(label);
        assertNotNull(label,v);
        while(!v.isClickable()) v=(View)v.getParent();
        assertTrue(v.performClick());
    }
    @Test public void homeToEbike() {
        click("地图选点");
        for(Travel.Mode m:Travel.Mode.values()) assertNotNull(find(m.label));
        click("电瓶车");
        assertNull(find("在沿途预览路线"));
        click("电瓶车出发 · 高德地图");
        Intent intent=shadowOf(screen).getNextStartedActivity();
        assertEquals("com.autonavi.minimap",intent.getPackage());
        assertEquals("OnRideNavi",intent.getData().getQueryParameter("featureName"));
        assertEquals("elebike",intent.getData().getQueryParameter("rideType"));
        assertNull(intent.getData().getQueryParameter("slat"));
    }
    @Test public void customOriginAndBack() {
        screen.choose(SH); click("电瓶车"); click("我的位置");
        screen.choose(new Place("杭州",30.2,120.1));
        assertNull(find("电瓶车出发 · 高德地图"));
        click("在高德地图规划电瓶车路线");
        Intent intent=shadowOf(screen).getNextStartedActivity();
        assertEquals("30.2",intent.getData().getQueryParameter("slat"));
        assertEquals("elebike",intent.getData().getQueryParameter("rideType"));
        screen.onBackPressed();
        assertNotNull(find("最近查看"));
    }
    @Test public void unsupportedEbikeIsNotBicycle() {
        screen.choose(new Place("New York",40.71,-74));
        click("电瓶车"); assertNull(find("在 Google 地图查看路线"));
        assertNull(find("电瓶车出发 · 高德地图"));
        click("骑行"); click("在 Google 地图查看路线");
        assertEquals("bicycling",shadowOf(screen).getNextStartedActivity().getData().getQueryParameter("travelmode"));
    }
    @Test public void bookmarksPersistAndSearchCancels() {
        screen.choose(SH); click("收藏"); click("关闭路线"); assertNotNull(find("我的收藏"));
        click("搜索地点或地址"); click("取消搜索");
        assertNotNull(find("我的收藏"));
        click(SH.name); click("取消收藏"); click("关闭路线"); assertNull(find("我的收藏"));
    }

    @Test public void leaveSearchCancelsOutstandingRequest() throws Exception {
        click("搜索地点或地址");
        EditText input=screen.findViewById(R.id.search_field);
        assertNotNull(input);
        input.setText("上海");
        screen.submit();
        assertTrue(screen.started.await(2,TimeUnit.SECONDS));
        screen.choose(SH);
        assertTrue(screen.cancelled.await(2,TimeUnit.SECONDS));
        shadowOf(android.os.Looper.getMainLooper()).idle();
        assertNotNull(find("路线")); assertNull(find("过期结果"));
    }
    @Test public void deniedLocationStillAllowsPinSelection() {
        screen.onRequestPermissionsResult(5,new String[]{android.Manifest.permission.ACCESS_COARSE_LOCATION},
                new int[]{android.content.pm.PackageManager.PERMISSION_DENIED});
        click("地图选点"); click("步行");
        assertNotNull(find("在沿途预览路线"));
        assertNotNull(find("在高德地图规划步行路线"));
    }
    @Test public void swapOriginAndDestinationReversesRoute() {
        Place hz=new Place("杭州",30.2,120.1);
        screen.choose(SH); click("我的位置");
        screen.choose(hz);
        click("交换起点和终点");
        click("在高德地图规划驾车路线");
        Intent intent=shadowOf(screen).getNextStartedActivity();
        assertEquals("31.23",intent.getData().getQueryParameter("slat"));
        assertEquals("30.2",intent.getData().getQueryParameter("dlat"));
    }
    @Test public void tiltCallbackSyncsButtonAndCorruptStorageIsTolerated() {
        screen.tilted(true);
        assertNotNull(find("2D"));
        screen.tilted(false);
        assertNotNull(find("3D"));
        screen.getSharedPreferences("places",Context.MODE_PRIVATE).edit()
                .putString("saved","[{\"name\":\"坏点\",\"lat\":999,\"lon\":0},{\"name\":\"上海人民广场\",\"lat\":31.23,\"lon\":121.47}]")
                .apply();
        screen.choose(SH);
        assertNotNull(find("取消收藏"));
    }
    @Test public void corruptSavedInstanceStateRecoversSafely() {
        Bundle bad=new Bundle();
        bad.putString("mode","UNKNOWN_MODE");
        bad.putString("end","坏点");
        bad.putDouble("endLat",Double.NaN);
        bad.putDouble("endLon",Double.POSITIVE_INFINITY);
        ActivityController<TestActivity> restored=Robolectric.buildActivity(TestActivity.class).create(bad).start().resume();
        assertNotNull(restored.get());
        restored.pause().stop().destroy();
    }
    public static class NoAmapActivity extends TestActivity {
        @Override public void startActivity(Intent intent) {
            if("com.autonavi.minimap".equals(intent.getPackage()))
                throw new ActivityNotFoundException("Amap not installed");
            super.startActivity(intent);
        }
    }
    @Test public void missingAmapShowsEbikeFallbackDialog() {
        ActivityController<NoAmapActivity> c=Robolectric.buildActivity(NoAmapActivity.class).setup();
        NoAmapActivity act=c.get();
        shadowOf(android.os.Looper.getMainLooper()).idle();
        act.choose(SH);
        View tab=find(act.getWindow().getDecorView(),"电瓶车");
        assertNotNull(tab);
        while(!tab.isClickable()) tab=(View)tab.getParent();
        assertTrue(tab.performClick());
        View btn=find(act.getWindow().getDecorView(),"电瓶车出发 · 高德地图");
        assertNotNull(btn);
        while(!btn.isClickable()) btn=(View)btn.getParent();
        assertTrue(btn.performClick());
        android.app.AlertDialog dialog=org.robolectric.shadows.ShadowAlertDialog.getLatestAlertDialog();
        assertNotNull(dialog);
        assertTrue(dialog.isShowing());
        dialog.getButton(DialogInterface.BUTTON_POSITIVE).performClick();
        shadowOf(android.os.Looper.getMainLooper()).idle();
        Intent web=shadowOf(act).getNextStartedActivity();
        assertNotNull(web);
        assertTrue(String.valueOf(web.getData()).startsWith("https://uri.amap.com/navigation?"));
        // Also verify switching to in-app cycling preview via the neutral button.
        assertTrue(btn.performClick());
        android.app.AlertDialog dialog2=org.robolectric.shadows.ShadowAlertDialog.getLatestAlertDialog();
        assertNotNull(dialog2);
        assertTrue(dialog2.isShowing());
        dialog2.getButton(DialogInterface.BUTTON_NEUTRAL).performClick();
        shadowOf(android.os.Looper.getMainLooper()).idle();
        assertNotNull(find(act.getWindow().getDecorView(),"在沿途预览路线"));
        c.pause().stop().destroy();
    }
}
