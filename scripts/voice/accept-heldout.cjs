#!/usr/bin/env node
// Separate acceptance entry point. Never adjusts runtime code or converts failures into passes.
const fs=require('node:fs'),crypto=require('node:crypto'),path=require('node:path');
const seal=JSON.parse(fs.readFileSync(path.join(__dirname,'../../docs/voice/ACCEPTANCE_FREEZE.json')));
const hash=crypto.createHash('sha256').update(fs.readFileSync(path.join(__dirname,'../../Shared/Voice/HouseholdVoice.js'))).digest('hex');
if(hash!==seal.engineSHA256)throw Error('Interpreter differs from pre-heldout freeze; obtain a new blind acceptance set.');
process.argv[2]='heldout';require('./evaluate.cjs');
