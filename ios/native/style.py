"""Build the native vector style locally from the public OpenMapTiles schema."""
import json
from pathlib import Path

def style():
    layers=[]
    def layer(name,kind,source,paint,zoom=0,where=None,layout=None):
        item={'id':name,'type':kind,'paint':{kind+'-'+key:value for key,value in paint.items()}}
        if source: item.update(source='osm',**{'source-layer':source})
        if where: item['filter']=where
        if layout: item['layout']=layout
        if zoom: item['minzoom']=zoom
        layers.append(item)
    def klass(*values):return ['in','class',*values]
    def stops(*args):return {'base':1.38,'stops':[list(x) for x in zip(args[::2],args[1::2])]}
    layer('ground','background',None,dict(color='#f7f5ef'))
    for key,src,cols in [('neighbourhood','landuse',('residential','suburb','quarter')),('urban','landuse',('commercial','industrial','retail')),('green','landcover',('wood','grass','farmland','scrub')),('garden','landuse',('grass','village_green','recreation_ground','cemetery','meadow')),('health','landuse',('hospital',)),('education','landuse',('school','university','college'))]:
        layer(key,'fill',src,dict(color=dict(neighbourhood='#edece8',urban='#f3ece1',green='#c7e9bd',garden='#b4e4b1',health='#f7dedf',education='#f6e9d5')[key]),5,klass(*cols))
    layer('park','fill','park',dict(color='#bee9ae',opacity=.77),6)
    layer('water','fill','water',dict(color='#91d6f3'))
    layer('river','line','waterway',dict(color='#8ed6f5',width=stops(7,.45,13,2.5,18,17)),7)
    layer('buildings','fill','building',dict(color='#e5e2da',**{'outline-color':'#dbd9d1'}),14)
    layer('borders','line','boundary',dict(color='#c1b9c3',width=stops(1,.55,8,1.5),dasharray=[3,2]),1,['<=','admin_level',4])
    roads=[('path',('path','track'),14,.6,4),('small',('service','minor','residential','unclassified'),11,2,15),('middle',('secondary','tertiary'),8,3,18),('main',('primary','trunk'),6,4,22),('fast',('motorway',),5,5,24)]
    for outline in (True,False):
        for name,classes,z,mid,end in roads:
            d=1.5 if outline else 0
            color=('#e3c595' if name=='fast' else '#dcdad5') if outline else ('#ffdb94' if name=='fast' else '#ffffff')
            layer(('outline-' if outline else 'road-')+name,'line','transportation',dict(color=color,width=stops(min(13,z),.65+d*.35,14,mid+d,18,end+d)),z,klass(*classes),{'line-cap':'round','line-join':'round'})
    layer('rail','line','transportation',dict(color='#a6a7b1',width=stops(11,.75,16,2),dasharray=[4,2]),10,klass('rail','transit'))
    layer('towers','fill-extrusion','building',{'height':['coalesce',['get','render_height'],7],'base':['coalesce',['get','render_min_height'],0],'color':'#ddd9d2','opacity':.88},14,['!has','hide_3d'])
    def caption(name,src,zoom,size,color,where=None,path=False):
        layout={'text-field':['coalesce',['get','name:zh'],['get','name_zh'],['get','name'],['get','name:en']],'text-font':['Noto Sans Regular'],'text-size':size,'text-padding':3,'text-max-width':10}
        if path: layout.update({'symbol-placement':'line','text-max-angle':32,'symbol-spacing':300})
        layers.append({'id':name,'type':'symbol','source':'osm','source-layer':src,'minzoom':zoom,'layout':layout,'paint':{'text-color':color,'text-halo-color':'#ffffff','text-halo-width':1.35}})
        if where: layers[-1]['filter']=where
    caption('street','transportation_name',12,12,'#55565f',path=True)
    caption('water-label','water_name',7,12,'#397198')
    for group,kinds,color in [('transit',('railway','bus','subway','airport'),'#1762af'),('park',('park','garden','stadium'),'#23824b'),('culture',('museum','theatre','college','school'),'#9566b7'),('food',('restaurant','cafe','fast_food'),'#b96424'),('medical',('hospital','pharmacy'),'#cd4160')]:
        caption('poi-'+group,'poi',14,12,color,klass(*kinds))
    caption('poi-other','poi',16,12,'#766454',['!in','class','railway','bus','subway','airport','park','garden','stadium','museum','theatre','college','school','restaurant','cafe','fast_food','hospital','pharmacy'])
    for values,z,size in [(('neighbourhood','suburb','quarter'),12,14),(('village','town'),9,14),(('city',),4,16),(('state','province'),4,15),(('country',),1,17)]:
        caption('place-'+values[0],'place',z,size,'#464a53',klass(*values))
        layers[-1]['maxzoom']={'country':6,'state':9,'city':13,'village':15,'neighbourhood':17}[values[0]]
    return {'version':8,'name':'Yantu','sources':{'osm':{'type':'vector','url':'https://tiles.openfreemap.org/planet'}},'glyphs':'https://tiles.openfreemap.org/fonts/{fontstack}/{range}.pbf','layers':layers}

if __name__=='__main__':
    Path(__file__).with_name('World.json').write_text(json.dumps(style(),ensure_ascii=False,separators=(',',':')))
