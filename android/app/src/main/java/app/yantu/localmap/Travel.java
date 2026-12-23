package app.yantu.localmap;

import java.io.*;
import java.math.BigDecimal;
import java.net.URLEncoder;
import java.util.*;
import java.util.regex.*;

final class Travel {
    static boolean valid(double lat, double lon) {
        return lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180;
    }
    static double wrapLon(double lon) {
        if (!Double.isFinite(lon)) return Double.NaN;
        double w = Math.IEEEremainder(lon, 360);
        return Math.max(-180, Math.min(180, w));
    }
    static String coord(double value) {
        if (value == 0) return "0";
        return BigDecimal.valueOf(value).stripTrailingZeros().toPlainString();
    }
    // Coordinates inside the application are always WGS84, including MapLibre and GPS.
    static final class Place {
        final String name;
        final double lat, lon;
        Place(String name, double lat, double lon) {
            if (!valid(lat, lon))
                throw new IllegalArgumentException("Invalid WGS84 point");
            this.name = name == null ? "" : name;
            this.lat = lat;
            this.lon = lon;
        }
        String pair() { return String.format(Locale.ROOT, "%.6f,%.6f", lat, lon); }
        double distance(Place b) {
            double x = Math.sin(Math.toRadians(b.lat - lat) / 2);
            double y = Math.sin(Math.toRadians(b.lon - lon) / 2);
            double h = x*x + Math.cos(Math.toRadians(lat))*Math.cos(Math.toRadians(b.lat))*y*y;
            return 12742 * Math.asin(Math.sqrt(Math.min(1, h)));
        }
    }

    enum Mode {
        CAR("驾车",0,"driving","auto"), WALK("步行",2,"walking","pedestrian"),
        BUS("公交",1,"transit",null), BIKE("骑行",3,"bicycling","bicycle"),
        EBIKE("电瓶车",3,null,null);
        final String label, google, costing;
        final int amap;
        Mode(String label, int amap, String google, String costing) {
            this.label=label; this.amap=amap; this.google=google; this.costing=costing;
        }
    }

    // Natural Earth rings are used only to choose the default provider.
    static final class Region {
        private final int[] xy;
        Region(InputStream input) throws IOException {
            int[] values = new int[8192];
            int n = 0;
            Pattern pair = Pattern.compile("\\{(-?\\d+),(-?\\d+)\\}");
            try (BufferedReader in = new BufferedReader(new InputStreamReader(input, "UTF-8"))) {
                for (String line; (line=in.readLine())!=null && !line.startsWith("};"); ) {
                    Matcher m = pair.matcher(line);
                    while (m.find()) {
                        if (n == values.length) values = Arrays.copyOf(values,n*2);
                        values[n++] = Integer.parseInt(m.group(1));
                        values[n++] = Integer.parseInt(m.group(2));
                    }
                }
            }
            if (n < 8 || values[n-2]!=0) throw new IOException("Invalid service area");
            xy = Arrays.copyOf(values,n);
        }
        boolean local(Place p) {
            if (p == null || p.lat < 15 || p.lat > 54 || p.lon < 73 || p.lon > 135) return false;
            double x = p.lon*1e6, y = p.lat*1e6;
            boolean inside = false;
            int start = 0;
            for (int i=0; i<xy.length; i+=2) {
                if (xy[i]==0) { start=i+2; continue; }
                int j = xy[i+2]==0 ? start : i+2;
                if ((xy[i+1]>y)!=(xy[j+1]>y) &&
                    x<xy[i]+(y-xy[i+1])*(xy[j]-xy[i])/(xy[j+1]-xy[i+1])) inside=!inside;
            }
            return inside;
        }
        boolean domestic(Place start, Place end) {
            return local(end) && (start==null || local(start));
        }
    }

    static String encode(String s) {
        try { return URLEncoder.encode(s==null?"":s,"UTF-8").replace("+","%20"); }
        catch (UnsupportedEncodingException e) { throw new AssertionError(e); }
    }
    // Leave the origin unspecified for current-location handoffs. The target app asks
    // for its own location. Never turn a custom departure into live navigation.
    static String external(Region region, Place custom, Place end, Mode mode, boolean live) {
        if (live && (mode!=Mode.EBIKE || custom!=null)) throw new IllegalArgumentException();
        if (region.domestic(custom,end)) {
            if (live) return "amapuri://openFeature?featureName=OnRideNavi&rideType=elebike"
                    +"&sourceApplication=Yantu&dev=1&lat="+coord(end.lat)+"&lon="+coord(end.lon);
            return "amapuri://route/plan/?sourceApplication=Yantu&dev=1&t="+mode.amap
                   +"&dlat="+coord(end.lat)+"&dlon="+coord(end.lon)+"&dname="+encode(end.name)
                   +(custom==null?"":"&slat="+coord(custom.lat)+"&slon="+coord(custom.lon)+"&sname="+encode(custom.name))
                   +(mode==Mode.EBIKE?"&rideType=elebike":mode==Mode.BIKE?"&rideType=bike":"");
        }
        if (mode.google==null) return null;
        return "https://www.google.com/maps/dir/?api=1&travelmode="+mode.google
                +"&destination="+end.pair()+(custom==null?"":"&origin="+custom.pair());
    }
    static String amapWeb(Place custom, Place end, Mode mode) {
        if (end == null || mode == null) return null;
        String m = mode == Mode.CAR ? "car" : mode == Mode.BUS ? "bus" : mode == Mode.WALK ? "walk" : "ride";
        return "https://uri.amap.com/navigation?"
                + (custom == null ? "" : "from=" + coord(custom.lon) + "," + coord(custom.lat) + "&")
                + "to=" + coord(end.lon) + "," + coord(end.lat)
                + "&mode=" + m + "&coordinate=wgs84&src=Yantu&callnative=1";
    }
    static String street(Place p) {
        return "https://www.google.com/maps/@?api=1&map_action=pano&viewpoint="+p.pair();
    }
    static String chinaStreet(Place p, boolean baidu) {
        if (baidu) return "https://api.map.baidu.com/marker?location=" + coord(p.lat) + "," + coord(p.lon)
                + "&title=" + encode("查看街景") + "&content=" + encode("选定位置")
                + "&output=html&coord_type=wgs84&src=webapp.yantu.localmap";
        return "https://uri.amap.com/marker?position=" + coord(p.lon) + "," + coord(p.lat)
                + "&coordinate=wgs84&src=Yantu&callnative=1";
    }
    static String share(Place p) {
        String lat = coord(p.lat), lon = coord(p.lon);
        return "https://www.openstreetmap.org/?mlat="+lat+"&mlon="+lon+"#map=16/"+lat+"/"+lon;
    }
}
