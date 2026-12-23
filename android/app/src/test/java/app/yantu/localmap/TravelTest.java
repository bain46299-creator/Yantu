package app.yantu.localmap;

import org.json.*;
import org.junit.*;
import static org.junit.Assert.*;
import static app.yantu.localmap.Travel.*;
import java.io.*;
import java.util.*;

public class TravelTest {
    private static Region region;
    private final Place a=new Place("杭州",30.25,120.16), b=new Place("上海 & 人民广场",31.2317,121.4737),
            ny=new Place("New York",40.71,-74.00);

    @BeforeClass public static void setup() throws Exception {
        region=new Region(new FileInputStream("../../ios/native/ServiceAreas.inc"));
    }
    @Test public void jurisdictions() {
        assertTrue(region.local(a)); assertTrue(region.local(b)); assertFalse(region.local(ny));
        assertTrue(region.local(new Place("海口",20.04,110.3)));
        assertFalse(region.local(new Place("首尔",37.56,126.97)));
        assertFalse(region.local(new Place("香港",22.28,114.17)));
        assertFalse(region.local(new Place("东京",35.68,139.76)));
        assertTrue(a.distance(ny)>4000); assertTrue(a.distance(b)<200);
    }
    @Test public void ebikeUsesDedicatedAction() {
        String s=external(region,null,b,Mode.EBIKE,true);
        assertTrue(s.contains("featureName=OnRideNavi&rideType=elebike"));
        assertTrue(s.contains("dev=1")); assertFalse(s.contains("slat="));
        assertNull(external(region,null,ny,Mode.EBIKE,true));
        assertNull(external(region,a,ny,Mode.EBIKE,false));
        assertNull(external(region,ny,a,Mode.EBIKE,false));
        assertThrows(IllegalArgumentException.class,()->external(region,a,b,Mode.EBIKE,true));
    }
    @Test public void plansPreserveOriginAndEscapeNames() {
        String s=external(region,a,b,Mode.EBIKE,false);
        assertTrue(s.contains("slat=30.25&slon=120.16"));
        assertTrue(s.contains("%20%26%20")); assertTrue(s.contains("t=3&"));
        assertTrue(s.endsWith("rideType=elebike"));
        assertTrue(external(region,null,a,Mode.BIKE,false).endsWith("rideType=bike"));
        assertTrue(external(region,null,a,Mode.BUS,false).contains("t=1&"));
        assertTrue(external(region,null,a,Mode.WALK,false).contains("t=2&"));
        assertTrue(external(region,null,ny,Mode.WALK,false).contains("travelmode=walking"));
        assertTrue(street(ny).contains("viewpoint=40.710000,-74.000000"));
    }
    @Test public void noMisleadingPreview() throws Exception {
        for (Mode mode:Arrays.asList(Mode.EBIKE,Mode.BUS))
            assertThrows(IllegalArgumentException.class,()->Services.routeBody(a,b,mode));
        assertEquals("bicycle",new JSONObject(Services.routeBody(a,b,Mode.BIKE)).getString("costing"));
    }
    @Test public void searchRejectsMalformedPoints() throws Exception {
        assertEquals(1,Services.parseResults("[null,{}, {display_name:'A',lat:31,lon:121},{display_name:'X',lat:91,lon:181}]").size());
        assertEquals("30.250000,120.160000",Services.search("30.25，120.16").get(0).pair());
        assertThrows(IllegalArgumentException.class,()->new Place("",Double.NaN,0));
    }
    @Test public void validAndTruncatedPolyline() throws Exception {
        JSONObject json=new JSONObject("{trip:{summary:{length:0.02,time:50},legs:[{shape:'??gEgE',maneuvers:[{instruction:'直行'}]}]}}");
        Services.Trip trip=new Services.Trip(json);
        assertEquals(2,trip.path.size());
        assertEquals(.0001,trip.path.get(1).lat,1e-7);
        assertEquals(1,trip.minutes);
        assertEquals("直行",trip.steps.get(0));
        json.getJSONObject("trip").getJSONArray("legs").getJSONObject(0).put("shape","??g");
        assertThrows(JSONException.class,()->new Services.Trip(json));
    }

    @Test public void guidanceRequiresFreshPreciseOnRouteLocation() throws Exception {
        String s="{trip:{summary:{length:0.02,time:50},legs:[{shape:'??gEgEgEgE',maneuvers:["
            +"{instruction:'起步',begin_shape_index:0},{instruction:'左转',begin_shape_index:1},"
            +"{instruction:'目的地',begin_shape_index:2}]}]}}";
        Services.Trip trip=new Services.Trip(new JSONObject(s));
        assertTrue(trip.canGuide);
        Guidance guide=new Guidance(trip);
        Place start=trip.path.get(0);
        assertEquals(-1,guide.update(start,5,13000).instruction);
        assertEquals(-1,guide.update(start,75,100).instruction);
        assertEquals(-1,guide.update(ny,5,100).instruction);
        assertTrue(guide.update(start,5,100).title.contains("左转"));
        assertTrue(guide.update(trip.path.get(2),4,200).title.contains("接近目的地"));
        assertFalse(new Services.Trip(new JSONObject(s.replace("index:2","index:200"))).canGuide);
    }
}
