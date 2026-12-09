#!/usr/bin/env node
'use strict';
const assert=require('node:assert/strict');
const fs=require('node:fs');
const os=require('node:os');
const path=require('node:path');
const {execFileSync}=require('node:child_process');
const dir=fs.mkdtempSync(path.join(os.tmpdir(),'crow-manifest-'));
const helper=path.resolve(__dirname,'../platforms/aredn/crow-preserve-config.sh');
const required=['/etc/crow.conf','/etc/crow.conf.override','/usr/local/crow/crow.conf','/usr/local/crow/crow.conf.override'];
try {
 for(const initial of [null,'/custom/settings','/custom/settings\n/etc/crow.conf\n']) {
  const file=path.join(dir,'nested','crow.conf');
  if(fs.existsSync(file)) fs.unlinkSync(file);
  if(initial!==null){fs.mkdirSync(path.dirname(file),{recursive:true});fs.writeFileSync(file,initial);}
  execFileSync('sh',[helper,file]);
  const first=fs.readFileSync(file,'utf8');
  for(const entry of required)assert.equal(first.split('\n').filter(x=>x===entry).length,1);
  if(initial!==null)assert.ok(first.startsWith(initial));
  execFileSync('sh',[helper,file]);
  assert.equal(fs.readFileSync(file,'utf8'),first,'repeat installation is idempotent');
 }
 console.log('PASS: fresh, retained, missing-newline, custom-entry and repeated-install manifests');
} finally {fs.rmSync(dir,{recursive:true,force:true});}
