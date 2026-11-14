// Kör: node Tests/js/run.js
const fs=require('fs'), path=require('path'), os=require('os'), assert=require('assert');
const ROOT=path.join(__dirname,'..','..');
const R=require(path.join(ROOT,'Resources/report/render.js'));
assert.equal(R.stundPeriodLabel('2026-11-01','2026-11-15'),'1–15 november 2026');
assert.equal(R.stundPeriodLabel('2026-11-01','2026-11-30'),'november 2026');
assert.equal(R.stundPeriodLabel('2026-10-16','2026-11-15'),'16 okt – 15 nov 2026');
assert.equal(R.stundClock(5400),'1:30'); assert.equal(R.stundMoney(14687.5),'14 687,50 kr'); assert.equal(R.stundMoney(1175),'1 175 kr');
const comments=['Broschyr PDF','Annons Dagens Industri, korrektur','Bildspel till mässan <utkast 2>','Rollup & skyltar','Möte med Lina om höstkampanjen samt genomgång av nya mallar för sociala medier','Retusch produktbilder'];
const entries=[];
for(let d=1;d<=15;d++){ if([1,7,8,14,15].includes(d)) continue; const n=(d%3)+1; for(let i=0;i<n;i++) entries.push({date:`2026-11-${String(d).padStart(2,'0')}`,seconds:900*(1+((d*7+i*3)%9)),comment:comments[(d+i)%6],project:i==2?'Webb':'Grafiskt arbete',client:'Videotech',rate:1175,billable:true,createdAt:`2026-11-${d}T0${i}:00:00Z`}); }
const input={from:'2026-11-01',to:'2026-11-15',generated:'2026-11-16',sender:{name:'DAY Studio AB',details:'Exempelgatan 1, 541 00 Skövde\nOrg.nr 559000-0000'},entries,showAmounts:true};
const m=R.stundBuildModel(input);
const sumH=m.entries.reduce((a,e)=>a+e.hoursNum,0); assert.ok(Math.abs(sumH-m.total.hoursNum)<1e-9);
assert.ok(Math.abs(m.total.amountNum-m.total.hoursNum*1175)<0.01);
assert.equal(m.client,'Videotech'); assert.equal(m.manyProjects,true);
for(const t of ['Standard','Per projekt']){ const html=R.stundRender(fs.readFileSync(path.join(ROOT,'Resources/Mallar',t+'.html'),'utf8'),JSON.stringify(input)); assert.ok(!html.includes('{{'),t+' has leftovers'); assert.ok(html.includes('&lt;utkast 2&gt;')); }
const e=R.stundRender(fs.readFileSync(path.join(ROOT,'Resources/Mallar/Standard.html'),'utf8'),{from:'2026-11-01',to:'2026-11-15',entries:[]}); assert.ok(e.includes('Ingen tid'));
assert.throws(()=>R.stundRender('{{#a}}x',{from:'2026-01-01',to:'2026-01-01'}),/stängs aldrig/);

// Bryggan: samma siffror som Harvest gav för samma post (0,29 h à 1 175 kr = 340,75 kr).
const tmp=fs.mkdtempSync(path.join(os.tmpdir(),'stund-'));
const running=new Date(Date.now()-1800*1000).toISOString();
fs.writeFileSync(path.join(tmp,'stund.json'),JSON.stringify({version:1,clients:[{id:'c1',name:'Videotech'},{id:'c2',name:'WIO'}],
 projects:[{id:'p1',clientId:'c1',name:'Grafiskt arbete',rate:1175,archived:false},{id:'p2',clientId:'c2',name:'Design',archived:false}],
 entries:[{id:'e1',projectId:'p1',date:'2026-11-09',seconds:1044,comment:'-Broschyr PDF',rate:1175,billable:true},
          {id:'e2',projectId:'p2',date:'2026-11-10',seconds:3600,comment:'Skisser',billable:true},
          {id:'e3',projectId:'p1',date:'2026-11-10',seconds:0,comment:'Går nu',rate:1000,billable:true,runningSince:running}]}));
process.env.STUND_HOME=tmp;
const B=require(path.join(ROOT,'bridge/server/index.js'));
const v=B.timeEntries({from:'2026-11-09',to:'2026-11-09',client:'video'});
assert.deepEqual(v.total,{hours:0.29,amount:340.75}); assert.deepEqual(v.byDay,{'2026-11-09':{hours:0.29,amount:340.75}});
assert.equal(v.entries[0].notes,'-Broschyr PDF');
const all=B.timeEntries({from:'2026-11-01',to:'2026-11-30'});
assert.equal(all.entries.length,3); assert.equal(all.byDay['2026-11-10'].hours,1.5); assert.equal(all.byDay['2026-11-10'].amount,500);
assert.equal(B.status().running.project,'Grafiskt arbete'); assert.equal(B.listProjects().projects.length,2);
const init=B.handle({jsonrpc:'2.0',id:1,method:'initialize',params:{protocolVersion:'2025-06-18'}}); assert.equal(init.result.protocolVersion,'2025-06-18');
assert.equal(B.handle({jsonrpc:'2.0',method:'notifications/initialized'}),null);
assert.equal(B.handle({jsonrpc:'2.0',id:2,method:'tools/list'}).result.tools.length,3);
assert.ok(B.handle({jsonrpc:'2.0',id:3,method:'tools/call',params:{name:'nope'}}).error);
console.log('ok',m.total.hours,m.total.amount,m.entries.length);
