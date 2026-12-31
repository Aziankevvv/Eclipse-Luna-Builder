-- Simulate Plethora canvas calls and verify geometry, selection, and cleanup.
local function run(fallback)
 local recorded,anchors,removed,frames={},{},0,0
 local E=setmetatable({},{__index=_G})
 local function object()return {remove=function()removed=removed+1 end}end
 local group={addBox=function(x,y,z,w,h,d,c)
  assert(type(x)=="number"and type(y)=="number"and type(z)=="number")
  recorded[#recorded+1]={x=x,y=y,z=z,w=w,h=h,d=d,c=c}
  return object()
 end,addLine=function(a,b,n,c)assert(#a==3 and #b==3 and n==2);return object()end,remove=function()removed=removed+1 end}
 E.peripheral={getNames=function()return{"left"}end,wrap=function()return {canvas3d=function()return {create=function()anchors[#anchors+1]=true;return group end}end,canvas=function()return {addText=function()return object()end}end}end}
 E.gps={locate=function()if not fallback then return 112,22,112 end end}
 E.read=function()return "112.0 / 22 / 112.0"end
 E.term={clear=function()end,setCursorPos=function()end};E.print=function()end
 local function matchColor(c)
  local t={};for _,b in ipairs(recorded)do if b.c==c then t[#t+1]=b end end;return t
 end
 local events={"3","v","f","0","+","r","q"}
 E.os=setmetatable({pullEvent=function()
  frames=frames+1
  local m=matchColor(0x36E5BF88)
  if frames==1 or frames>=5 then
   assert(#m==16,"Expected 16 sealer rows")
   local count=0;for _,p in ipairs(m)do assert(p.d==24);count=count+p.d end;assert(count==384)
  elseif frames==2 then
   assert(#m==48,"Detailed bank must show every sealer")
   for _,p in ipairs(m)do
    assert(math.floor(p.x+112)==105 or math.floor(p.x+112)==107,"Wrong bank row")
    assert(p.y+22>=13 and p.y+22<14)
   end
  elseif frames==3 then assert(#m==0 and #matchColor(0xBD8DFFAA)==4,"Expected two grating patches on both levels")
  elseif frames==4 then assert(#recorded==0,"Floor should be lines only")end
  if frames==6 then assert(math.abs(m[1].y+22-13.29)<1e-6,"Y correction missing")end
  recorded={};return "char",events[frames]
 end},{__index=os})
 assert(loadfile("luna_oxygen_overlay.lua","t",E))("0","0","0")
 assert(frames==7 and #anchors==2 and removed>50,"Expected re-anchor and object cleanup")
end
run(false);run(true)
print("PASS: 384 exact planned row positions, 48-block bank, 16 gratings, manual/GPS anchoring, Y adjustment and cleanup.")
