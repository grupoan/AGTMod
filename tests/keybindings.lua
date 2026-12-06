package.path='mod/?.lua;'..package.path
local Input=require 'lib.BulletTrack.f11_gesture'
local keys=Input.newBindings();keys:load({})
assert(keys:label('tapa')=='1 / Numpad 1')
assert(keys:hudLabel('tapa')=='1 / Num1','HUD uses compact names without changing normal labels')
assert(keys:hudLabel('toggle')=='Del'and keys:hudLabel('ip')=='NumEnter')
assert(keys:label('hudcursor')=='X','X is the default HUD cursor toggle')
local saved=0
local function save()saved=saved+1;return true end
keys:begin('tapa',1);keys:onMessage(0x100,117,0)
assert(saved==0,'Window event must not write to configuration')
assert(keys:apply(save)and keys:label('tapa')=='F6 / Numpad 1')
assert(keys:hudLabel('tapa')=='F6 / Num1','Compact labels follow customized keys')
keys:begin('tapa',2);keys:onMessage(0x100,118,0)
assert(keys:apply(save)and keys:label('tapa')=='F6 / F7')
local reloaded=Input.newBindings();reloaded:load(keys.values)
local pressed=reloaded:sample(function(code)return code==118 end)
assert(pressed[49]and pressed[97],'Alternate shortcut dispatches same function')
keys:begin('slaprt',1);keys:onMessage(0x100,117,0)
assert(not keys:apply(save),'Key already assigned to another function must be rejected')
keys:begin('tapa',2);keys:onMessage(0x100,8,0)
assert(keys:apply(save)and keys:label('tapa')=='F6','Only selected alternate is removed')
assert(keys:restore(save)and keys:label('tapa')=='1 / Numpad 1')
return 'Public dual-key shortcuts passed'
