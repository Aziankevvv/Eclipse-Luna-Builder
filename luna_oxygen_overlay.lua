-- Eclipse Luna Oxygen planning overlay for Plethora (Minecraft 1.12.2).
-- Read-only: draws the proposed central 384-sealer array, never places or digs.
-- Run on the player's Neural Interface with an Overlay Glasses module.
-- Usage: luna_oxygen_overlay ORIGIN_X ORIGIN_Y ORIGIN_Z [gps|manual] [Y_OFFSET]
local args={...}
local function integer(v)
 local n=tonumber(v)
 return n and n==math.floor(n) and n or nil
end
local ox,oy,oz=integer(args[1]),integer(args[2]),integer(args[3])
assert(ox and oy and oz,"Usage: luna_oxygen_overlay ORIGIN_X ORIGIN_Y ORIGIN_Z [gps|manual] [Y_OFFSET]")
assert(oy>=0 and oy+63<=255,"Invalid Luna build origin height")
local mode=args[4]or"gps"
assert(mode=="gps"or mode=="manual","Choose gps or manual")
local correction=tonumber(args[5]or"0")
assert(correction,"Invalid vertical correction")
local glasses
for _,name in ipairs(peripheral.getNames())do
 local p=peripheral.wrap(name)
 if p and p.canvas3d and p.canvas then glasses=p;break end
end
assert(glasses,"No Plethora Overlay Glasses. Install in your Neural Interface.")
local root,hud,anchor,view
local children={}
local colours={machine=0x36E5BF88,pipe=0x3FAFFF88,power=0xFFCB5988,tank=0xBD8DFFAA,transfer=0xFF967199,floor=0xB2C7D9FF,vent=0xBD8DFFAA,guide=0xBD8DFFFF}
local function remove(object)if object then pcall(object.remove)end end
local function clearChildren()
 for _,obj in ipairs(children)do remove(obj)end
 children={}
 remove(hud);hud=nil
end
local function clear()
 clearChildren();remove(root);root=nil
end
local function readAnchor()
 if mode=="gps"then
  local ok,x,y,z=pcall(gps.locate,4)
  if ok and x and y and z then return x,y,z end
  print("GPS unavailable. Use F3 XYZ instead.")
 end
 print("Stand still. Enter exact decimal F3 XYZ (player feet):")
 local input=read():gsub("/"," ")
 local x,y,z=input:match("^%s*([%+%-%.%d]+)%s+([%+%-%.%d]+)%s+([%+%-%.%d]+)%s*$")
 x,y,z=tonumber(x),tonumber(y),tonumber(z)
 assert(x and y and z,"Expected three F3 coordinates separated by spaces")
 return x,y,z
end
local function reanchor()
 clear()
 local x,y,z=readAnchor()
 assert(math.abs(x-(ox+112.5))<=80 and math.abs(z-(oz+112.5))<=80 and math.abs(y-(oy+13))<=80,"Move closer to the central Luna dome and verify the build origin")
 anchor={x=x,y=y,z=z}
 root=glasses.canvas3d().create()
end
local function xyz(x,y,z)return {ox+x-anchor.x,oy+y-anchor.y+correction,oz+z-anchor.z}end
local function box(x,y,z,w,h,d,c)
 local p=xyz(x,y,z)
 local obj=root.addBox(p[1],p[2],p[3],w,h,d,c)
 children[#children+1]=obj
end
local function line(x,y,z,X,Y,Z,c)
 local obj=root.addLine(xyz(x,y,z),xyz(X,Y,Z),2,c)
 children[#children+1]=obj
end
local function floor()
 local x,z,X,Z=95,98,131,128
 for _,y in ipairs({12,13})do
  line(x,y,z,X,y,z,colours.floor);line(X,y,z,X,y,Z,colours.floor)
  line(X,y,Z,x,y,Z,colours.floor);line(x,y,Z,x,y,z,colours.floor)
 end
 for _,xx in ipairs({x,X})do for _,zz in ipairs({z,Z})do line(xx,12,zz,xx,13,zz,colours.floor)end end
end
local function vents()
 for _,x in ipairs({83,141})do
  for _,y in ipairs({18,21})do
   box(x,y+.875,112,2,.125,2,colours.vent)
  end
  -- guide columns, not additional blocks to place
  for _,xx in ipairs({x,x+2})do
   for _,z in ipairs({112,114})do line(xx,17,z,xx,23,z,colours.guide)end
  end
 end
end
local function cable(x)box(x+.29,13+.29,101,.42,.42,26,colours.power)end
local function bank(i,detailed)
 local x=98+(i-1)*4
 box(x,13,98,1,1,1,colours.tank)
 box(x+.16,13+.18,99,.68,.64,1,colours.transfer)
 box(x+.27,13+.27,100,.46,.46,25,colours.pipe)
 if detailed then
  for z=101,124 do
   box(x-1+.04,13+.04,z+.04,.92,.92,.92,colours.machine)
   box(x+1+.04,13+.04,z+.04,.92,.92,.92,colours.machine)
   -- The highlighted front of the west sealer is SOUTH; east is NORTH.
   box(x-1+.17,13+.19,z+.92,.66,.55,.06,0xF5FFFFFF)
   box(x+1+.17,13+.19,z+.02,.66,.55,.06,0xF5FFFFFF)
  end
 else
  box(x-1+.04,13+.04,101, .92,.92,24,colours.machine)
  box(x+1+.04,13+.04,101, .92,.92,24,colours.machine)
 end
end
local function render()
 clearChildren()
 floor()
 if view=="vents" then vents()
 elseif view~="floor"then
  if type(view)=="number"and view>0 then
   bank(view,true)
   local x=98+(view-1)*4;cable(x-2);cable(x+2)
  else
   for i=1,8 do bank(i,false)end
   for i=0,8 do cable(96+i*4)end
   box(96,13+.29,126+.29,33,.42,.42,colours.power)
  end
  vents()
 end
 local name=view=="vents"and"VENTS / 16 GRATING"or view=="floor"and"FOUNDATION / 36 x 30"or view==0 and"ALL / 384 SEALERS"or("BANK "..view.." / 48 SEALERS")
 hud=glasses.canvas().addText({5,5},"LUNA OXYGEN | "..name.."\nGreen: Sealer | Blue: O2 | Yellow: Power\nPurple: Tank/Grating | Orange: Translocator\n0: all | 1-8: bank | V: vents | F: floor | R: anchor | +/-: Y | Q: exit",0xFFFFFFFF,1)
 term.clear();term.setCursorPos(1,1)
 print("ECLIPSE LUNA - OXYGEN OVERLAY")
 print(name)
 print(("Origin: %d %d %d"):format(ox,oy,oz))
 print(("Platform X %d..%d  Y %d  Z %d..%d"):format(ox+95,ox+130,oy+12,oz+98,oz+127))
 print(("Sealers Y %d; each row Z %d..%d"):format(oy+13,oz+101,oz+124))
 if type(view)=="number"and view>0 then
  local x=ox+98+4*(view-1)
  print(("Sealer X %d (S), %d (N)"):format(x-1,x+1))
  print(("Oxygen X %d | Power X %d, %d"):format(x,x-2,x+2))
 end
 print(("Grating: X %d..%d / %d..%d"):format(ox+83,ox+84,ox+141,ox+142))
 print(("Y %d and %d | Z %d..%d"):format(oy+18,oy+21,oz+112,oz+113))
 print(("Y correction: %.2f"):format(correction))
 print("0 all | 1-8 bank | V vents | F floor")
 print("R re-anchor | + - adjust Y | Q exit")
 print("Read-only preview. Verify actual world blocks before replacing any.")
end
local function main()
 view=0;reanchor();render()
 while true do
  local _,c=os.pullEvent("char");c=c:lower()
  if c=="q"then return
  elseif c=="r"then reanchor();render()
  elseif c=="v"then view="vents";render()
  elseif c=="f"then view="floor";render()
  elseif c=="+"or c=="="then correction=correction+.25;render()
  elseif c=="-"then correction=correction-.25;render()
  else local i=integer(c);if i and i>=0 and i<=8 then view=i;render()end end
 end
end
local ok,err=pcall(main);clear()
if not ok then error(err,0)end
