#!/usr/bin/env node
'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs'),path=require('node:path'),os=require('node:os');
const {execFileSync}=require('node:child_process');
const root=process.env.CROW_SOURCE_ROOT || path.resolve(__dirname,'..');
const entries=fs.readFileSync(path.join(root,'platforms/aredn/upgrade.conf'),'utf8').split('\n').map(s=>s.trim()).filter(s=>s&&!s.startsWith('#'));
const required=['/etc/crow.conf','/etc/crow.conf.override','/usr/local/crow/crow.conf','/usr/local/crow/crow.conf.override'];
for(const entry of required)assert.ok(entries.includes(entry),`Missing firmware preservation: ${entry}`);
// Exercise the preservation manifest as an archive/restore round trip, including
// both supported override locations. No live firmware or node is touched.
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'crow-fw-preserve-'));
try {
 const old=path.join(dir,'old'),restored=path.join(dir,'restored');fs.mkdirSync(old);fs.mkdirSync(restored);
 for(const entry of required){let f=path.join(old,entry);fs.mkdirSync(path.dirname(f),{recursive:true});fs.writeFileSync(f,JSON.stringify({channels:[{namekey:'PreserveTest og=='}],marker:entry}));}
 const present=entries.filter(e=>fs.existsSync(path.join(old,e))).map(e=>e.replace(/^\//,''));
 fs.writeFileSync(path.join(dir,'files'),present.join('\n')+'\n');
 execFileSync('tar',['-cf',path.join(dir,'state.tar'),'-C',old,'-T',path.join(dir,'files')]);
 execFileSync('tar',['-xf',path.join(dir,'state.tar'),'-C',restored]);
 for(const entry of required)assert.deepEqual(fs.readFileSync(path.join(restored,entry)),fs.readFileSync(path.join(old,entry)));
 console.log('PASS: both Crow base/override locations survive manifest archive/restore');
}finally{fs.rmSync(dir,{recursive:true,force:true});}
