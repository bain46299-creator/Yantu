package app.yantu.localmap;

import org.json.*;
import java.io.*;
import java.net.*;
import java.nio.charset.StandardCharsets;
import java.util.*;
import static app.yantu.localmap.Travel.*;

final class Services {
    static final class Trip {
        final List<Place> path = new ArrayList<>();
        final List<String> steps = new ArrayList<>();
        final List<Integer> turns = new ArrayList<>();
        boolean canGuide;
        final double km;
        final int minutes;
        Trip(JSONObject root) throws JSONException {
            JSONObject trip=root.getJSONObject("trip"), sum=trip.getJSONObject("summary");
            km=sum.getDouble("length");
            double seconds=sum.getDouble("time");
            if (!(km>0 && km<50000 && seconds>=0 && seconds<1e8)) throw new JSONException("Bad summary");
            minutes=Math.max(1,(int)Math.round(seconds/60));
            JSONObject leg=trip.getJSONArray("legs").getJSONObject(0);
            String encoded=leg.getString("shape");
            int[] offset={0};
            long lat=0, lon=0;
            while(offset[0]<encoded.length()) {
                lat+=delta(encoded,offset); lon+=delta(encoded,offset);
                if (path.size()>=100000) throw new JSONException("Line too big");
                if (lat<-90000000L || lat>90000000L || lon<-180000000L || lon>180000000L)
                    throw new JSONException("Point out of range");
                path.add(new Place("",lat/1e6,lon/1e6));
            }
            if (path.size()<2) throw new JSONException("Empty route");
            JSONArray maneuvers=leg.getJSONArray("maneuvers");
            canGuide=maneuvers.length()>=2 && maneuvers.length()<=500;
            for (int i=0; i<maneuvers.length() && i<500; i++) {
                String step=maneuvers.getJSONObject(i).optString("instruction","");
                int idx=maneuvers.getJSONObject(i).optInt("begin_shape_index",-1);
                if(step.isEmpty() || idx<0 || idx>=path.size() || (i>0 && idx<turns.get(i-1))) canGuide=false;
                turns.add(idx);
                if (!step.isEmpty()) steps.add(step);
            }
            canGuide=canGuide && turns.get(0)==0 && turns.get(turns.size()-1)==path.size()-1;
        }
        private static long delta(String s,int[] offset) throws JSONException {
            long value=0;
            for (int shift=0; shift<=30 && offset[0]<s.length(); shift+=5) {
                int next=s.charAt(offset[0]++)-63;
                if (next<0 || next>63) break;
                value|=(long)(next&31)<<shift;
                if (next<32) return (value>>>1)^-(value&1);
            }
            throw new JSONException("Invalid polyline6");
        }
    }

    static JSONObject point(Place p) throws JSONException {
        return new JSONObject().put("lat",p.lat).put("lon",p.lon);
    }
    static Place place(JSONObject obj) throws JSONException {
        return new Place(obj.optString("name","地图标记"),obj.getDouble("lat"),obj.getDouble("lon"));
    }
    static String routeBody(Place a,Place b,Mode mode) throws JSONException {
        if (mode.costing==null) throw new IllegalArgumentException("Unsupported preview");
        return new JSONObject().put("locations",new JSONArray().put(point(a)).put(point(b)))
            .put("costing",mode.costing).put("units","kilometers")
            .put("language","zh-CN").put("shape_format","polyline6").toString();
    }
    static Trip preview(Place a,Place b,Mode mode) throws Exception {
        String s=request("https://valhalla1.openstreetmap.de/route",routeBody(a,b,mode));
        return new Trip(new JSONObject(s));
    }

    // Submit-only queries, cached in RAM. Enforce one request per second across
    // configuration changes, including retries and concurrent activities.
    private static final Object SEARCH_LOCK=new Object();
    private static final LinkedHashMap<String, List<Place>> cache=new LinkedHashMap<>(32,0.75f,true);
    private static long lastSearch;
    static List<Place> search(String q) throws Exception {
        if (q==null) return Collections.emptyList();
        q=q.replace('\u3000',' ').trim();
        if (q.isEmpty()) return Collections.emptyList();
        String[] pair=q.split("[,，]");
        if (pair.length==2) {
            try {
                return Collections.singletonList(new Place(q,
                        Double.parseDouble(pair[0].trim()),Double.parseDouble(pair[1].trim())));
            } catch (IllegalArgumentException ignored) {}
        }
        long pause, prev, slot;
        synchronized (SEARCH_LOCK) {
            List<Place> hit=cache.get(q);
            if (hit!=null) return hit;
            long now=System.nanoTime();
            prev=lastSearch;
            long elapsed=lastSearch==0 ? 1100L : (now-lastSearch)/1000000L;
            pause=Math.max(0L,1100L-elapsed);
            slot=now+pause*1000000L;
            lastSearch=slot;
        }
        if (pause>0) {
            try { Thread.sleep(pause); }
            catch (InterruptedException e) {
                synchronized (SEARCH_LOCK) { if (lastSearch==slot) lastSearch=prev; }
                throw e;
            }
        }
        if (Thread.currentThread().isInterrupted()) throw new InterruptedException();
        String body=request("https://nominatim.openstreetmap.org/search?format=jsonv2&limit=8&accept-language=zh-CN,en&q="+encode(q),null);
        List<Place> result=Collections.unmodifiableList(parseResults(body));
        synchronized (SEARCH_LOCK) {
            if (cache.size()>=32) cache.remove(cache.keySet().iterator().next());
            cache.put(q,result);
        }
        return result;
    }
    static List<Place> parseResults(String body) throws JSONException {
        JSONArray array=new JSONArray(body);
        List<Place> result=new ArrayList<>();
        for (int i=0;i<array.length();i++) {
            JSONObject obj=array.optJSONObject(i);
            if (obj==null) continue;
            try {
                String name=obj.getString("display_name");
                if (!name.trim().isEmpty()) result.add(new Place(name,obj.getDouble("lat"),obj.getDouble("lon")));
            } catch (JSONException | IllegalArgumentException ignored) {}
        }
        return result;
    }
    private static String request(String endpoint,String post) throws IOException {
        HttpURLConnection c=(HttpURLConnection)new URL(endpoint).openConnection();
        try {
            c.setRequestProperty("Accept","application/json");
            c.setRequestProperty("User-Agent","Yantu-Android/2.5 (app.yantu.localmap)");
            c.setConnectTimeout(6000);
            c.setReadTimeout(9500);
            c.setInstanceFollowRedirects(false);
            if (post!=null) {
                c.setRequestMethod("POST");
                c.setDoOutput(true);
                c.setRequestProperty("Content-Type","application/json; charset=UTF-8");
                try(OutputStream out=c.getOutputStream()) { out.write(post.getBytes(StandardCharsets.UTF_8)); }
            }
            if (c.getResponseCode()!=200) throw new IOException("HTTP "+c.getResponseCode());
            try(InputStream in=c.getInputStream(); ByteArrayOutputStream out=new ByteArrayOutputStream()) {
                byte[] buf=new byte[8192];
                int n;
                while ((n=in.read(buf))!=-1) {
                    if (Thread.currentThread().isInterrupted() || out.size()+n>4000000)
                        throw new IOException("Cancelled or too large");
                    out.write(buf,0,n);
                }
                return out.toString("UTF-8");
            }
        } finally { c.disconnect(); }
    }
}
