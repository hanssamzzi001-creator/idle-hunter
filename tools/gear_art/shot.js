const {chromium}=require('playwright');
(async()=>{const jobs=JSON.parse(process.argv[2]);const b=await chromium.launch({args:['--use-gl=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
for(const [q,out,w,h] of jobs){const p=await b.newPage({viewport:{width:w||900,height:h||420},deviceScaleFactor:1});p.on('pageerror',e=>console.log('PE',e.message));p.on('console',m=>{if(m.type()==='error')console.log('C',m.text().slice(0,200))});
await p.goto('http://localhost:8790/'+q);await p.waitForFunction(()=>window.READY,null,{timeout:300000});
if(out.endsWith('.png')&&(q.startsWith('render')||q.startsWith('gear'))){const d=await p.evaluate(()=>document.querySelector('canvas').toDataURL('image/png'));require('fs').writeFileSync(out,Buffer.from(d.split(',')[1],'base64'));}
else await p.locator('#sheet').screenshot({path:out});await p.close();}
await b.close();})();
