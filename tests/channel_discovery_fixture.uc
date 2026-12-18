
let passed=0;
function check(name,got,want){if(sprintf("%J",got)!==sprintf("%J",want))die(sprintf("FAIL %s: %J != %J\n",name,got,want));passed++;printf("ok - %s\n",name);}
const channel=(function(){
/* @CHANNEL_CONSTANTS@ */
/* @CHANNEL_FUNCTIONS@ */
return {isAREDNPreset,isAREDNOnly,isMeshtasticPreset,isMeshcorePreset,getAllChannelNamekeys:function(){return ["AREDN og==","%LocalOps og==","#RemoteOps fixture-key","Private fixture-key"];}};
})();
let targets=[],events=[],outgoing=[];
const platform={getTargetsByIdAndNamekey:function(){return targets;}};
const event={queue:function(m){push(events,m);}};
const router={queue:function(m){push(outgoing,m);}};
const message={createMessage:function(to,from,namekey,type,payload,extra){return {to,data:{command:payload},hop_limit:extra.hop_limit};}};
const node={toMe:function(m){return m.to===1;}};
/* @COMMAND_FUNCTIONS@ */
post(["channels"],"socket",null);
const local=events[0].reply;
check("local public listing includes discovered named channel, not just joined channels",length(local),5);
events=[];post(["channels","world"],"socket",null);
check("no MeshIP forwarder: world reports an explicit error",events[0].reply,["No MeshIP forwarder found."]);
check("error is sent only to requesting socket",[length(events),events[0].socket],[1,"socket"]);
check("no forwarder: no network request queued",length(outgoing),0);
targets=[{id:9,bridge:[{meshcore:{}}]}];events=[];post(["channels","world"],"socket",null);
check("a LoRa bridge does not satisfy world lookup",events[0].reply,["No MeshIP forwarder found."]);
events=[];post(["channels","local"],"socket",null);
check("explicit local command retains the local listing",events[0].reply,local);
targets=[{id:10,bridge:[{meship:{}}]},{id:11,bridge:[{meship:{}}]}];events=[];outgoing=[];post(["channels","world"],"socket",null);
check("world uses first discovered MeshIP forwarder only",outgoing[0].to,10);
check("world queues a zero-hop public-channel query",[outgoing[0].data.command.cmd,outgoing[0].hop_limit],["get_public_channels",0]);
check("world waits for remote reply rather than immediately listing local",length(events),0);
process({to:1,from:10,data:{command:{cmd:"reply_public_channels",id:"socket",channels:slice(local,2)}}});
check("same channel names can return under distinct world header",events[0].reply,["Public channels on world network","&nbsp;",...slice(local,2)]);
outgoing=[];process({to:1,from:8,data:{command:{cmd:"get_public_channels",id:"socket"}}});
check("relay replies with its own visible public catalog",outgoing[0].data.command.channels,slice(local,2));
check("relay reply is direct and zero-hop",[outgoing[0].to,outgoing[0].hop_limit],[8,0]);
printf("PASS: %d channel-command behavior checks\n",passed);
