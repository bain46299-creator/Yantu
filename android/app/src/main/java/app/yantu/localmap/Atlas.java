package app.yantu.localmap;

import android.animation.ValueAnimator;
import android.content.Context;
import android.graphics.Color;
import android.os.Bundle;
import android.view.View;
import com.google.gson.JsonElement;
import org.maplibre.android.MapLibre;
import org.maplibre.android.camera.*;
import org.maplibre.android.exceptions.InvalidLatLngBoundsException;
import org.maplibre.android.geometry.*;
import org.maplibre.android.maps.*;
import org.maplibre.android.style.layers.*;
import org.maplibre.android.style.sources.GeoJsonSource;
import org.maplibre.geojson.*;
import java.util.*;
import static org.maplibre.android.style.layers.PropertyFactory.*;
import static app.yantu.localmap.Travel.*;

class Atlas {
    interface Delegate {
        void choose(Place p);
        void mapPressed();
        void loaded(boolean success);
        default void tilted(boolean is3d) {}
    }
    private MapView view;
    private MapLibreMap map;
    private Style style;
    private Place pin, fix, departure;
    private Services.Trip route;
    private Delegate delegate;
    private boolean disposed, loaded;
    private final Runnable check=()->{ if(!disposed && !loaded) delegate.loaded(false); };

    View create(Context context,Bundle state,Delegate callback) {
        delegate=callback;
        MapLibre.getInstance(context);
        MapLibreMapOptions config=MapLibreMapOptions.createFromAttributes(context)
                .logoEnabled(false).attributionEnabled(false).compassEnabled(false)
                .camera(new CameraPosition.Builder().target(new LatLng(31.2317,121.4737)).zoom(14.4).build());
        view=new MapView(context,config);
        view.onCreate(state);
        view.addOnDidFailLoadingMapListener(message->{if(!disposed) callback.loaded(false);});
        view.addOnDidFinishRenderingMapListener(full->{
            if(full && !disposed && style!=null && !loaded) {
                loaded=true; view.removeCallbacks(check); callback.loaded(true);
            }
        });
        view.getMapAsync(m->{
            if(disposed) return;
            map=m;
            map.addOnCameraIdleListener(()->{
                if(!disposed && map!=null) callback.tilted(map.getCameraPosition().tilt>=15);
            });
            map.addOnMapLongClickListener(p->{
                LatLng wrapped=p.wrap();
                double lat=Math.max(-90,Math.min(90,wrapped.getLatitude()));
                double lon=wrapLon(wrapped.getLongitude());
                if(valid(lat,lon)) callback.choose(new Place("地图标记",lat,lon));
                return true;
            });
            map.addOnMapClickListener(p->{
                if(style!=null) {
                    List<Feature> hits=map.queryRenderedFeatures(map.getProjection().toScreenLocation(p),
                        "poi-other","poi-park","poi-transit","poi-medical","poi-food","poi-culture");
                    for(Feature f:hits) if(f.geometry() instanceof Point) {
                        Point point=(Point)f.geometry();
                        double lat=point.latitude(), lon=wrapLon(point.longitude());
                        if(!valid(lat,lon)) continue;
                        for(String key:new String[]{"name:zh","name_zh","name","name:en"}) {
                            JsonElement el=f.getProperty(key);
                            if(el!=null && el.isJsonPrimitive() && el.getAsJsonPrimitive().isString()) {
                                String label=el.getAsString().trim();
                                if(!label.isEmpty()) {
                                    callback.choose(new Place(label,lat,lon));
                                    return true;
                                }
                            }
                        }
                    }
                }
                callback.mapPressed();
                return true;
            });
            reload();
        });
        return view;
    }
    void reload() {
        if(map==null || disposed) return;
        loaded=false;
        style=null;
        view.removeCallbacks(check);
        view.postDelayed(check,14000);
        map.setStyle(new Style.Builder().fromUri("asset://World.json"),s->{
            if(disposed || map==null) return;
            style=s;
            if(s.getSource("trip")==null) {
                s.addSource(new GeoJsonSource("trip",empty()));
                s.addLayer(new LineLayer("edge","trip").withProperties(lineWidth(9f),lineColor(Color.WHITE),
                        lineCap(Property.LINE_CAP_ROUND),lineJoin(Property.LINE_JOIN_ROUND)));
                s.addLayer(new LineLayer("path","trip").withProperties(lineWidth(5.5f),lineColor(0xff007aff),
                        lineCap(Property.LINE_CAP_ROUND),lineJoin(Property.LINE_JOIN_ROUND)));
                circle("departure",0xff465367,6f);
                circle("pin",0xffff334b,9f);
                circle("gps",0xff0085ff,8f);
            }
            refresh();
        });
    }
    private void circle(String id,int color,float size) {
        style.addSource(new GeoJsonSource(id,empty()));
        style.addLayer(new CircleLayer(id,id).withProperties(circleColor(color),circleRadius(size),
                    circleStrokeColor(Color.WHITE),circleStrokeWidth(3f)));
    }
    private static FeatureCollection empty() {
        return FeatureCollection.fromFeatures(new Feature[0]);
    }
    private void dot(String key,Place p) {
        GeoJsonSource src=style.getSourceAs(key);
        if(src==null) return;
        if(p==null) src.setGeoJson(empty()); else src.setGeoJson(Point.fromLngLat(p.lon,p.lat));
    }
    void location(Place p) { fix=p; if(style!=null) dot("gps",p); }
    void draw(Place start,Place end,Services.Trip trip) {
        departure=start; pin=end; route=trip; refresh();
    }
    private void refresh() {
        if(style==null) return;
        dot("departure",departure); dot("pin",pin); dot("gps",fix);
        GeoJsonSource src=style.getSourceAs("trip");
        if(src==null) return;
        if(route==null) src.setGeoJson(empty());
        else {
            List<Point> points=new ArrayList<>();
            for(Place p:route.path) points.add(Point.fromLngLat(p.lon,p.lat));
            src.setGeoJson(LineString.fromLngLats(points));
        }
    }
    void fit(int bottom) {
        if(map==null || route==null || route.path.size()<2 || view.getHeight()==0 || view.getWidth()==0) return;
        LatLngBounds.Builder box=new LatLngBounds.Builder();
        for(Place p:route.path) box.include(new LatLng(p.lat,p.lon));
        int gap=Math.round(38*view.getResources().getDisplayMetrics().density);
        int side=Math.min(gap,view.getWidth()/4);
        int top=Math.min(gap*2,view.getHeight()/4);
        int foot=Math.min(Math.max(gap,bottom+gap),view.getHeight()/2);
        try {
            fly(CameraUpdateFactory.newLatLngBounds(box.build(),side,top,side,foot));
        } catch(InvalidLatLngBoundsException e) {
            focus(route.path.get(0));
        }
    }
    Place center() {
        if(map==null || map.getCameraPosition().target==null) return null;
        LatLng c=map.getCameraPosition().target.wrap();
        double lat=Math.max(-90,Math.min(90,c.getLatitude()));
        double lon=wrapLon(c.getLongitude());
        return valid(lat,lon)?new Place("地图中心",lat,lon):null;
    }
    private void fly(CameraUpdate update) {
        if(ValueAnimator.areAnimatorsEnabled()) map.easeCamera(update,410);
        else map.moveCamera(update);
    }
    void focus(Place p) {
        if(map!=null) fly(CameraUpdateFactory.newLatLngZoom(new LatLng(p.lat,p.lon),15.65));
    }
    void follow(Place p) {
        if(map==null) return;
        double zoom=Math.max(15.65,map.getCameraPosition().zoom);
        fly(CameraUpdateFactory.newLatLngZoom(new LatLng(p.lat,p.lon),zoom));
    }
    void north() { if(map!=null) fly(CameraUpdateFactory.bearingTo(0)); }
    boolean tilt() {
        if(map==null) return false;
        CameraPosition pos=map.getCameraPosition();
        boolean up=pos.tilt<15;
        fly(CameraUpdateFactory.newCameraPosition(new CameraPosition.Builder(pos)
                .tilt(up?53:0).zoom(up?Math.max(15.7,pos.zoom):pos.zoom).build()));
        return up;
    }
    void start(){ if(view!=null) view.onStart(); }
    void resume(){ if(view!=null) view.onResume(); }
    void pause(){ if(view!=null) view.onPause(); }
    void stop(){ if(view!=null) view.onStop(); }
    void memory(){ if(view!=null) view.onLowMemory(); }
    void save(Bundle b){ if(view!=null) view.onSaveInstanceState(b); }
    void close(){
        disposed=true; style=null; map=null;
        if(view!=null) { view.removeCallbacks(check); view.onDestroy(); }
    }
}
