const {chromium}=require('playwright');
(async()=>{const jobs=JSON.parse(process.argv[2]);const b=await chromium.launch({args:['--use-gl=swiftshader','--enable-unsafe-swiftshader','--ignore-gpu-blocklist']});
for(const [q,out] of jobs){const p=await b.newPage({viewport:{width:768,height:768}});p.on('pageerror',e=>console.log('PE',out,e.message));
await p.goto('http://localhost:8765/gear/parts.html?'+q);await p.waitForFunction(()=>window.READY,null,{timeout:400000});
await p.locator('#sheet').screenshot({path:out,omitBackground:true});await p.close();}await b.close();})();
