// Source functions are injected by run_aredn_propagation_tests.js.
// All IPs are documentation addresses. All I/O is inert, including system().
const BROADCAST = 0xffffffff;
const AREDN = "AREDN og==";
const MC = "MeshCore izOH6cXN6mrJ5e26oRXNcg==";
let passed = 0;
function check(name, got, want) {
    if (sprintf("%J", got) !== sprintf("%J", want))
        die(sprintf("FAIL %s: got %J; expected %J\n", name, got, want));
    passed++;
    printf("ok %d - %s\n", passed, name);
}
function copy(value) { return json(sprintf("%J", value)); }
function noop() {}
global.DEBUG0 = noop; global.DEBUG1 = noop; global.DEBUG2 = noop;
const channel = (function() {
    /* @CHANNEL_CONSTANTS@ */
    /* @CHANNEL_FUNCTIONS@ */
    return {
        isAREDNPreset, isAREDNOnly, isMeshtasticPreset, isMeshcorePreset, isDirect,
        updateRemoteNameKeys: noop,
        getLocalChannelByNameKey: function(key) { return key === AREDN || key === MC ? {namekey:key} : null; }
    };
})();
function makeNode(nodeId, mute) {
    /* @NODE_CONSTANTS@ */
    let me = {id:nodeId, role:mute ? ROLE_CLIENT_MUTE : ROLE_CLIENT};
    /* @NODE_FUNCTIONS@ */
    return {id, isBroadcast, toMe, fromMe, canForward, BROADCAST};
}
function makePlatform(localNode, config, supernode, published) {
    /* @PLATFORM_CONSTANTS@ */
    const LOCATION_SOURCE_INTERNAL = 2;
    const node = localNode;
    const ucdata = {};
    let bynamekey={}, byid={}, stores={}, myid, bridges=[];
    let meshipEnabled=false,meshtasticEnabled=false,meshcoreEnabled=false,meshipBridgeEnabled=false;
    let storesEnabled=null,hasMeshIpForwarder=false,maxBinarySize=1048576,ramMessages=false,storageState="internal",storeSort=0;
    const state={published,advertised:null,localRoute:false,routeChecks:0};
    const services={
        published:function(topic){return copy(state.published);},
        publish:function(id,topic,info){state.advertised={id,topic,info};}
    };
    const uci={cursor:function(){return {get:function(section,key,option){
        if(option==="enable")return supernode ? "1":"0";
        if(option==="wifimac")return "02:00:00:00:00:01";
        if(option==="hostname")return "TEST-NODE";
        if(option==="wifi_ip")return "192.0.2.1";
        return null;
    }};}};
    const fs={readfile:function(){return "MemFree: 102400 kB\n";}};
    const timers={setInterval:noop};
    const babel={getHostRoutes:function(){return [];}};
    function system(command){state.routeChecks++;return state.localRoute ? 0:1;}
    function setupStorage(config) {}
    function imageQuotaPrune() {}
    function startServiceWatcher() {}
    /* @PLATFORM_FUNCTIONS@ */
    setup(config);
    mergePlatformConfig(config);
    publish({id:node.id(),private_key:"INERT-FIXTURE"},[{namekey:AREDN}]);
    refreshTargets();
    return {state,refreshTargets,getTargetsByIdAndNamekey,getTargetById,canAcceptIPAddress};
}
function makeMeshIP(platform, config) {
    /* @MESHIP_CONSTANTS@ */
    const state={sent:[],incoming:null,bind:null};
    const fake={
        bind:function(addr){state.bind=addr;},listen:noop,
        send:function(data,flags,address){push(state.sent,{address:copy(address),msg:json(data)});return length(data);},
        recvmsg:function(){return state.incoming;}
    };
    const socket={AF_INET:2,SOCK_DGRAM:2,create:function(){return fake;},error:function(){return "fixture";}};
    /* @MESHIP_FUNCTIONS@ */
    setup(config);
    return {state,isBridge,send,recv};
}
function makeRouter(node,platform,meship) {
    /* @ROUTER_CONSTANTS@ */
    const radio={sent:[]};
    const nodedb={getNode:function(){return null;}};
    /* @ROUTER_FUNCTIONS@ */
    setBackends({
        meshtastic:{enabled:true,send:function(msg){push(radio.sent,"meshtastic");}},
        meshcore:{enabled:true,send:function(msg){push(radio.sent,"meshcore");}}
    });
    let delivered=0;
    registerApp({process:function(){delivered++;}});
    return {queue,process,queueId,radio,delivered:function(){return delivered;}};
}
function service(id,ip,channels,bridge,store) {return {id,ip,channels,bridge,store};}
function packet(from,options) {
    let msg={from,to:BROADCAST,namekey:AREDN,id:101,hop_limit:7,transport:"native",data:{text_message:"offline fixture"}};
    for(let key in options) msg[key]=options[key];
    return msg;
}
function ips(targets){return sort(map(targets,t=>t.ip));}
function fresh(id,supernode,published,extra) {
    const config={meship:{},role:"client",...(extra ?? {})};
    const node=makeNode(id,false);
    const platform=makePlatform(node,config,supernode,published);
    const meship=makeMeshIP(platform,config);
    return {config,node,platform,meship,router:makeRouter(node,platform,meship)};
}
const local=service(2,"192.0.2.2",[AREDN]);
const forwarder=service(10,"192.0.2.10",["Other og=="],[{meship:{}}]);
const remote=service(3,"198.51.100.3",[AREDN]);
let f=fresh(1,false,[local,forwarder]);
check("discovery retains Raven-compatible topic",f.platform.state.advertised.topic,"KN6PLV.raven.v1");
check("native transport binds UDP 4404",f.meship.state.bind.port,4404);
check("channel fan-out without forwarding excludes unrelated forwarder",ips(f.platform.getTargetsByIdAndNamekey(BROADCAST,AREDN,false)),[local.ip]);
check("positive forwarding budget adds discovered MeshIP forwarder",ips(f.platform.getTargetsByIdAndNamekey(BROADCAST,AREDN,true)),sort([local.ip,forwarder.ip]));
check("known direct recipient bypasses broadcast fan-out",ips(f.platform.getTargetsByIdAndNamekey(2,AREDN,true)),[local.ip]);
f.platform.state.published=[local,remote,forwarder];f.platform.refreshTargets();
check("visible remote subscriber is selected without a geographic-distance check",ips(f.platform.getTargetsByIdAndNamekey(BROADCAST,AREDN,false)),[local.ip,remote.ip]);
f.platform.state.published=[local];f.platform.refreshTargets();
check("service withdrawal removes the remote target",ips(f.platform.getTargetsByIdAndNamekey(BROADCAST,AREDN,false)),[local.ip]);
check("no forwarder plus missing table-20 route rejects remote native ingress",f.platform.canAcceptIPAddress(remote.ip),false);
f.platform.state.localRoute=true;
check("table-20 route permits native ingress without forwarder",f.platform.canAcceptIPAddress(local.ip),true);
f.platform.state.localRoute=false;f.platform.state.published=[local,forwarder];f.platform.refreshTargets();
const routeChecks=f.platform.state.routeChecks;
check("discovered MeshIP forwarder permits native ingress",f.platform.canAcceptIPAddress(remote.ip),true);
check("forwarder admission does not require a per-source table-20 match",f.platform.state.routeChecks,routeChecks);
f.meship.state.incoming={data:sprintf("%J",packet(3,{})),address:{address:remote.ip}};
check("receive records UDP source independently from message from-id",f.meship.recv().ipaddress,remote.ip);
f.platform.state.published=[local];f.platform.refreshTargets();
check("native receive applies missing-reply-path rejection",f.meship.recv(),null);

// Complete application path: A -> local Crow supernode -> discovered remote B.
// Underlying IP routers/supernodes are not extra Crow forwarding steps.
f=fresh(1,false,[local,forwarder]);
f.router.queue(packet(1,{}));f.router.process();
check("origin sends individual unicasts, including its forwarder",ips(map(f.meship.state.sent,s=>({ip:s.address.address}))),sort([local.ip,forwarder.ip]));
check("application broadcast id does not become IP broadcast",f.meship.state.sent[0].msg.to,BROADCAST);
check("AREDN-only channel never emits to the mock LoRa backends",f.router.radio.sent,[]);
let superA=fresh(10,true,[service(1,"192.0.2.1",[AREDN]),remote],{meshtastic:{},meshcore:{},textstore:{},messages:{},role:"client_mute"});
check("supernode enables MeshIP bridge mode",superA.meship.isBridge(),true);
check("supernode upgrades client_mute role for forwarding",superA.config.role,"client");
check("supernode removes Meshtastic, MeshCore, textstore and messages config",[superA.config.meshtastic,superA.config.meshcore,superA.config.textstore,superA.config.messages],[null,null,null,null]);
check("supernode advertises a MeshIP forwarding service",superA.platform.state.advertised.info.bridge,[{meship:{}}]);
superA.router.queue(copy(f.meship.state.sent[0].msg));superA.router.process();
check("Crow supernode sends to advertised remote subscriber, not original sender",ips(map(superA.meship.state.sent,s=>({ip:s.address.address}))),[remote.ip]);
check("Crow supernode terminates application forwarding budget",superA.meship.state.sent[0].msg.hop_limit,0);
let receiver=fresh(3,false,[service(30,"198.51.100.30",[AREDN],[{meship:{}}])]);
receiver.meship.state.incoming={data:sprintf("%J",superA.meship.state.sent[0].msg),address:{address:forwarder.ip}};
receiver.router.queue(receiver.meship.recv());receiver.router.process();
check("remote receiver delivers zero-hop message locally",receiver.router.delivered(),1);
check("remote receiver does not retransmit zero-hop message",length(receiver.meship.state.sent)+length(receiver.router.radio.sent),0);
receiver.router.queue(copy(superA.meship.state.sent[0].msg));receiver.router.process();
check("duplicate id is delivered only once while retained",receiver.router.delivered(),1);

for(let preset in ["LongFast AQ==",MC]) {
    let s=fresh(10,true,[service(3,remote.ip,[preset])]);
    s.router.queue(packet(1,{namekey:preset}));s.router.process();
    check(`supernode does not export native broadcast on preset ${preset}`,length(s.meship.state.sent),0);
}
let encrypted=fresh(1,false,[local,forwarder]);
encrypted.router.queue(packet(1,{encrypted:true}));encrypted.router.process();
check("encrypted message is not forwarded",length(encrypted.meship.state.sent)+length(encrypted.router.radio.sent),0);
let direct=fresh(1,false,[local,forwarder]);
direct.router.queue(packet(1,{to:2,namekey:MC}));direct.router.process();
check("known direct-ID route is evaluated before preset broadcast policy",length(direct.meship.state.sent),1);
check("known direct-ID route sets zero hop budget",direct.meship.state.sent[0].msg.hop_limit,0);
let bridged=fresh(1,false,[service(2,local.ip,[MC]),forwarder]);
bridged.router.queue(packet(99,{transport:"meshcore",namekey:MC}));bridged.router.process();
check("joined LoRa ingress is copied to discovered channel subscriber",length(bridged.meship.state.sent),1);
check("LoRa ingress does not add unrelated forwarder or cross to another LoRa backend",[bridged.meship.state.sent[0].address.address,length(bridged.router.radio.sent)],[local.ip,0]);
let cache=fresh(1,false,[]);
check("first id enters duplicate cache",cache.router.queueId(1),true);
check("repeated id is suppressed",cache.router.queueId(1),false);
for(let id=2;id<=129;id++)cache.router.queueId(id);
check("duplicate cache is bounded, not permanent replay suppression",cache.router.queueId(1),true);
printf("PASS: %d native AREDN/MeshIP propagation checks; no network or RF I/O\n",passed);
