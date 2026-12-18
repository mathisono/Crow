#!/usr/bin/env node
'use strict';
// Execute production ucode functions with inert AREDN, socket and route adapters.
// No network, shell commands, credentials, service restarts or RF transmissions.
const fs = require('node:fs'), path = require('node:path');
const {spawnSync} = require('node:child_process');
const root = path.resolve(__dirname, '..');
const read = name => fs.readFileSync(path.join(root, name), 'utf8');
function functions(file, names) {
    const source = read(file);
    return names.map(name => {
        const start = source.indexOf(`function ${name}(`);
        const end = source.indexOf('\n}', start);
        if (start < 0 || end < 0) throw new Error(`Missing production function ${file}:${name}`);
        return source.slice(start, end + 2);
    }).join('\n');
}
function constants(file, start, end) {
    const source = read(file);
    const a = source.indexOf(start), b = source.indexOf(end, a);
    if (a < 0 || b < 0) throw new Error(`Missing constants in ${file}`);
    return source.slice(a, b).replace(/^export /gm, '');
}
const snippets = {
    CHANNEL_CONSTANTS: constants('channel.uc', 'const meshtasticChannelPresets', 'global.channelByNameKey'),
    CHANNEL_FUNCTIONS: functions('channel.uc', ['isAREDNPreset', 'isAREDNOnly', 'isMeshtasticPreset', 'isMeshcorePreset', 'isDirect']),
    NODE_CONSTANTS: constants('node.uc', 'export const ROLE_CLIENT', 'let me ='),
    NODE_FUNCTIONS: functions('node.uc', ['id', 'isBroadcast', 'toMe', 'fromMe', 'canForward']),
    PLATFORM_CONSTANTS: constants('platforms/aredn/platform.uc', 'const pubID', 'const LOCATION_SOURCE_INTERNAL'),
    PLATFORM_FUNCTIONS: functions('platforms/aredn/platform.uc', ['setup', 'mergePlatformConfig', 'publish', 'orderStores', 'refreshTargets', 'getTargetsByIdAndNamekey', 'getTargetById', 'canAcceptIPAddress']),
    MESHIP_CONSTANTS: constants('meship.uc', 'const PORT', 'export function setup'),
    MESHIP_FUNCTIONS: functions('meship.uc', ['setup', 'isBridge', 'recv', 'send']),
    ROUTER_CONSTANTS: constants('router.uc', 'const MAX_RECENT', 'export function setBackends'),
    ROUTER_FUNCTIONS: functions('router.uc', ['setBackends', 'registerApp', 'process', 'queueId', 'resolveGroupChannel', 'isLoRaIngress', 'isCompanionApiIngress', 'isDirectForLocalBridgeDevice', 'isJoinedBridgeChannel', 'filterLoRaIngressScope', 'enforceChannelAccess', 'queue']),
};
let fixture = fs.readFileSync(path.join(__dirname, 'aredn_propagation_fixture.uc'), 'utf8');
for (const [name, text] of Object.entries(snippets)) fixture = fixture.replace(`/* @${name}@ */`, text);
if (fixture.includes('/* @')) throw new Error('Unexpanded fixture marker');
if (process.argv.includes('--emit')) { process.stdout.write(fixture); process.exit(0); }
const result = spawnSync(process.env.UCODE || 'ucode', ['-'], {input:fixture, encoding:'utf8', timeout:30000});
if (result.error?.code === 'ENOENT') {
    console.log('SKIP: AREDN propagation requires ucode; set UCODE=/path/to/ucode or use --emit. No propagation tests executed.');
    process.exit(process.argv.includes('--require-native') ? 1 : 0);
}
if (result.error) throw result.error;
process.stdout.write(result.stdout || ''); process.stderr.write(result.stderr || '');
process.exit(result.status ?? 1);
