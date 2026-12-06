-- Run against the actual network callback, without loading the game or using opcodes.
local file=assert(io.open('mod/AdminGT/core.lua','rb'))
local source=file:read('*a'):gsub('\r\n','\n');file:close()
local callback=assert(source:match('(function var_0_2.onPlayerSync.-)\nfunction var_0_2.onPlayerStreamIn'))
local ticks=1000
local env=setmetatable({
 var_0_2={},modEnabled=true,spectatorConfirmed=true,watchedPlayerId=26,
 observedPlayer={id=26},modules={},weaponMonitor={interrupt=function()end},sprintMonitor={interrupt=function()end},
 cf={monitor={onSync=function()end,remove=function()end}},
 require=function(name)
  assert(name=='lib.BulletTrack.obs_codec')
  return {tick=function()return ticks end}
 end,
},{__index=_G})
local resets=assert(source:match('(function var_0_2.onPlayerStreamIn.-)\nlocal function recordWeaponShot'))
local chunk=assert(loadstring(callback..resets));setfenv(chunk,env);chunk()
local function sync(id,health,armor)env.var_0_2.onPlayerSync(id,{health=health,armor=armor})end
sync(26,100,75)
assert(env.observedPlayer.vitals.health==100 and env.observedPlayer.vitals.armor==75)
sync(27,10,20)
assert(env.observedPlayer.vitals.health==100,'Other targets must not replace the sample')
env.spectatorConfirmed=false;sync(26,1,1)
assert(env.observedPlayer.vitals.health==100,'Unconfirmed observation cannot update vitals')
env.spectatorConfirmed=true;ticks=2000;sync(26,0,0)
assert(env.observedPlayer.vitals.health==0 and env.observedPlayer.vitals.armor==0,'Zero is a known value')
assert(env.observedPlayer.vitals.at==2000)
for _,value in ipairs({-1,256,math.huge,0/0,'invalid'})do
 sync(26,value,50)
 assert(env.observedPlayer.vitals==nil,'Malformed sync must invalidate the previous value')
end
sync(26,100,50);env.observedPlayer={id=27};env.watchedPlayerId=27
assert(env.observedPlayer.vitals==nil,'A new profile starts without previous target values')
sync(26,1,1);assert(env.observedPlayer.vitals==nil)
sync(27,90,25);assert(env.observedPlayer.vitals.health==90)
env.var_0_2.onPlayerStreamOut(27);assert(env.observedPlayer.vitals==nil)
sync(27,90,25);env.var_0_2.onPlayerStreamIn(27);assert(env.observedPlayer.vitals==nil)
sync(27,90,25);env.var_0_2.onPlayerDeathNotification(1,27);assert(env.observedPlayer.vitals==nil)
sync(27,90,25)
env.modEnabled=false;sync(27,1,1)
assert(env.observedPlayer.vitals.health==90,'Disabled mod cannot update the sample')
return 'HUD vitals callback validation passed'
