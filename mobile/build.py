"""Build the offline iPhone experience and standalone browser test file."""
import base64
from pathlib import Path
import sys
import json
root=Path(__file__).resolve().parents[1]
sys.path.insert(0,str(root))
from tools.gather import gather
def read(name): return (root/name).read_text()
def encode(name): return base64.b64encode((root/name).read_bytes()).decode()
def js(value): return json.dumps(value,ensure_ascii=False).replace('</',r'<\/')
def replace(src,a,b):
    assert src.count(a)==1,a
    return src.replace(a,b)
fonts=''
for family,file in [('DM','dm-sans'),('Bric','bricolage-grotesque'),('Black','archivo-black'),('Mono','ibm-plex-mono')]:
    weight='100 900' if family in ('DM','Bric') else '400'
    fonts+=f"@font-face{{font-family:{family};font-weight:{weight};src:url(data:font/woff2;base64,{encode('assets/fonts/'+file+'.woff2')})}}"
data={'FEED':gather(),'QUOTES':json.loads(read('assets/quotes.json')),'BANK':json.loads(read('assets/voice.json')),
      'posters':{key:encode('mobile/samples/'+key+'.jpg') for key in ['rush','dusk']},'samples':{key:encode('mobile/samples/'+key+'.mp4') for key in ['rush','dusk']}}
script='const '+','.join(k+'='+js(v) for k,v in data.items())+';\n'
script+='\n'.join(read('src/'+key+'.js') for key in ['engine','narration','mix','icons'])
# Hooks specific to this edition. Keep the older desktop renderer byte-for-byte intact.
src=read('src/film.js')
src=replace(src,'let c;','let c, style;')
src=replace(src,"'#272550'", "style?.night || '#272550'")
src=replace(src,'p[0], p[1], p[0]', '...(style?.world ? [...style.world,style.world[0]] : [p[0],p[1],p[0]])')
src=replace(src,'begin(ctx);\n    let t =','style=f.style; begin(ctx);\n    let t =')
src=replace(src,'tween(local, 0.295, smooth)',"tween(local, style?.bold ? .073 : .4, smooth)")
src=replace(src,'caption(p.actual, light);','style?.bold ? punch(p,t,style) : caption(p.actual, light);')
src=replace(src,'return { paint, poster',read('mobile/cover.js')+'\nreturn { cover, paint, poster')
script+='\n'+src+'\n'+read('mobile/style.js')+'\n'+read('mobile/ui.js')
html=read('mobile/shell.html').replace('/*css*/',fonts+read('mobile/ui.css')).replace('/*scripts*/',script)
licenses={p.name:p.read_text() for p in sorted((root/'assets').rglob('*.LICENSE'))}
html=html.replace('/*notices*/',js(licenses))
path=Path(sys.argv[1]) if len(sys.argv)>1 else root/'ios/App/Reels.html'
path.write_text(html)
print(path,len(html))
