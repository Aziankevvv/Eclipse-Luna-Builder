-- Control screen for the dedicated Eclipse Luna construction computer.
local C=(function()
-- Eclipse Luna Orbital | CC:Tweaked 1.89.2, Minecraft 1.12.2
local C={proto="eclipse.luna.builder.singledock.v1"}
function C.hash(s)
 local h=0
 for i=1,#s do h=(h*131+s:byte(i))%2147483647 end
 return h
end
function C.read(path)
 local f=fs.open(path,"r"); if not f then return nil end
 local s=f.readAll(); f.close()
 local h,body=s:match("^(%d+)\n(.*)$")
 if not h or tonumber(h)~=C.hash(body) then return nil end
 local ok,v=pcall(textutils.unserialize,body)
 if ok and type(v)=="table" and type(v.seq)=="number" then return v end
end
function C.load(base)
 local a,b=C.read(base..".a"),C.read(base..".b")
 if a and b then return a.seq>=b.seq and a or b end
 if a or b then return a or b end
 if fs.exists(base..".a") or fs.exists(base..".b") then error("Both checkpoint copies invalid: "..base,0) end
 return nil
end
function C.save(base,v)
 v.seq=(v.seq or 0)+1
 local dst=base..(v.seq%2==1 and ".a" or ".b")
 local s=textutils.serialize(v)
 local tmp=base..".tmp"
 local f=assert(fs.open(tmp,"w"),"Cannot write checkpoint")
 f.write(tostring(C.hash(s)).."\n"..s); f.close()
 assert(C.read(tmp),"Checkpoint verification failed")
 if fs.exists(dst) then fs.delete(dst) end
 fs.move(tmp,dst)
end
function C.modem()
 for _,side in ipairs({"left","right","top","bottom","front","back"}) do
  if peripheral.getType(side)=="modem" then
   local p=peripheral.wrap(side)
   if p.isWireless and p.isWireless() then rednet.open(side);return side end
  end
 end
 error("Attach a wireless or Ender modem",0)
end
function C.integer(n)
 n=tonumber(n); if n and n==math.floor(n) then return n end
end
function C.pos(p)
 if not p then return "unknown" end
 return ("%d %d %d"):format(p.x,p.y,p.z)
end
return C

end)()
local M=(function()
-- Only explicitly registered sources; exact vanilla item ID and damage.
local M={}
function M.key(i)
 if type(i)~="table" or type(i.name)~="string" or (i.nbtHash and i.nbtHash~="") then return nil end
 return i.name.."@"..tostring(i.damage or i.metadata or 0)
end
function M.methods(n)
 local ok,ms=pcall(peripheral.getMethods,n);local out={}
 if ok and ms then for _,m in ipairs(ms)do out[m]=true end end
 return out
end
function M.condenser(n)return type(n)=="string"and n:lower():match("^projecte:condenser[%w_]*_%d+$")~=nil end
function M.inventory(n,source)
 local m=M.methods(n)
 if not(m.list and m.size and (not source or m.pushItems))then return false end
 local ok,v=pcall(peripheral.call,n,"list")
 return ok and type(v)=="table"
end
function M.list(n)
 local ok,v=pcall(peripheral.call,n,"list")
 assert(ok and type(v)=="table","Cannot list "..n)
 return v
end
function M.sourceRule(n,target)
 assert(M.inventory(n,true),"Source unavailable: "..n)
 local size=peripheral.call(n,"size")
 if M.condenser(n)then
  assert(size==84 or size==91,"Unsupported condenser layout: "..n.." size "..tostring(size))
  if size==91 then assert(target and target:match("^minecraft:[%w_]+@%d+$"),"MK1 requires explicit ITEM@META target")end
  return {size=size,target=target,condenser=true}
 end
 return {size=size,condenser=false}
end
function M.candidate(n)
 local s=n:lower()
 return M.condenser(n)or s:find("chest",1,true)or s:find("binniecore:tile_machine",1,true)
  or s:find("black_hole",1,true)or s:find("blackhole",1,true)
end
function M.makeManifest(need,palette)
 assert(type(need)=="table","Missing request manifest")
 local slots,amount,total={}, {},0
 for k,n in pairs(need)do assert(type(k)=="number" and palette[k] and type(n)=="number"and n==math.floor(n)and n>=1 and n<=960,"Invalid material request")end
 for k,p in ipairs(palette)do
  local n=need[k]or 0
  if n>0 then
   local key=p.name.."@"..p.meta
   amount[k]=n;total=total+n
   while n>0 do local q=math.min(64,n);slots[#slots+1]={k=k,key=key,count=q};n=n-q end
  end
 end
 assert(#slots>0 and #slots-(need[17] and 1 or 0)<=15 and total<=1024 and (need[17] or 0)<=64,"Request exceeds 15 material stacks + fuel")
 return slots,amount
end
function M.validateDock(list,slots,ready)
 local counts={}
 for idx,it in pairs(list)do
  if idx<=16 then
  local want=slots[idx]
  assert(want and M.key(it)==want.key and type(it.count)=="number"and it.count>0 and it.count<=want.count,"Unexpected pickup contents in slot "..tostring(idx))
  counts[want.k]=(counts[want.k]or 0)+it.count
  end
 end
 return counts
end
function M.same(a,b)
 for k,v in pairs(a)do if b[k]~=v then return false end end
 for k,v in pairs(b)do if a[k]~=v then return false end end
 return true
end
-- source list is indexed once per attempt; returns have priority; only MK2
-- output slots are exposed and MK1 is restricted to its manually registered target.
function M.sourceIndex(cfg)
 local idx={}
 local names={cfg.pickup}
 local other={}
 for n in pairs(cfg.sources or {})do other[#other+1]=n end
 table.sort(other);for _,n in ipairs(other)do names[#names+1]=n end
 for _,n in ipairs(names)do
  local rule=n==cfg.pickup and {size=peripheral.call(n,"size")}or cfg.sources[n]
  local ok,items=pcall(M.list,n)
  if ok and rule then
   if rule.condenser then
    local okSize,s=pcall(peripheral.call,n,"size");if not okSize or s~=rule.size then items={}end
   end
   local arr={}
   for slot,it in pairs(items)do
    local key=M.key(it)
    if type(slot)=="number"and (n~=cfg.pickup or slot>16) and key and type(it.count)=="number"and it.count>0
     and (not rule.condenser or (rule.size==84 and slot>=43 and slot<=84)or(rule.size==91 and key==rule.target and slot>=1 and slot<=91))then
     arr[#arr+1]={name=n,slot=slot,key=key,count=it.count}
    end
   end
   table.sort(arr,function(a,b)return a.slot<b.slot end)
   for _,v in ipairs(arr)do idx[v.key]=idx[v.key]or{};idx[v.key][#idx[v.key]+1]=v end
  end
 end
 return idx
end
-- Idempotent fill: physical pickup slots are the source of truth. Never remove
-- contents, never insert anything into a condenser, never fill a READY batch.
function M.fill(cfg,slots)
 local dock=M.list(cfg.pickup);M.validateDock(dock,slots)
 local idx=M.sourceIndex(cfg);local missing={}
 for i,w in ipairs(slots)do
  local have=dock[i]and dock[i].count or 0
  local still=w.count-have
  for _,s in ipairs(idx[w.key]or{})do
   if still<=0 then break end
   if s.count>0 then
    local req=math.min(still,s.count)
    local got=peripheral.call(s.name,"pushItems",cfg.pickup,s.slot,req,i)
    assert(type(got)=="number"and got>=0 and got<=req,"Uncertain transfer from "..s.name)
    local now=M.list(cfg.pickup);M.validateDock(now,slots)
    local actual=now[i]and now[i].count or 0
    assert(actual==have+got,"Pickup transfer verification failed")
    if s.name==cfg.pickup then
     local left=now[s.slot]and now[s.slot].count or 0
     assert(left==s.count-got,"Dock stock transfer verification failed")
    end
    dock=now;have=actual;still=w.count-have;s.count=s.count-got
   end
  end
  if still>0 then missing[w.k]=(missing[w.k]or 0)+still end
 end
 local counts=M.validateDock(M.list(cfg.pickup),slots)
 return missing,counts
end
-- Preserve all returned materials and fuel in the same chest. Move only
-- occupied staging slots to the storage section, never overwrite a stack.
function M.clearStage(cfg)
 local name=cfg.pickup
 local size=peripheral.call(name,"size")
 for i=1,16 do
  local list=M.list(name)
  while list[i] do
   local src=list[i];local key=M.key(src)
   assert(key,"Unsupported item in docking slot "..i)
   local dst
   for j=17,size do local it=list[j];if it and M.key(it)==key and it.count<64 then dst=j;break end end
   if not dst then for j=17,size do if not list[j] then dst=j;break end end end
   assert(dst,"Dock storage full: free slots 17 onwards")
   local previous=list[dst]and list[dst].count or 0
   local count=math.min(src.count,64-previous)
   local got=peripheral.call(name,"pushItems",name,i,count,dst)
   assert(type(got)=="number"and got>0 and got<=count,"Dock cannot move items between its own slots")
   local now=M.list(name);local left=now[i]and now[i].count or 0
   assert(left==src.count-got and (not now[i]or M.key(now[i])==key) and now[dst] and M.key(now[dst])==key and now[dst].count==previous+got,"Dock internal transfer verification failed")
   list=now
  end
 end
end
return M

end)()
local palette=(function()
return {
{name="minecraft:concrete",meta=15,label="Black Concrete",count=833},
{name="minecraft:concrete",meta=7,label="Gray Concrete",count=23889},
{name="minecraft:quartz_block",meta=1,label="Chiseled Quartz Block",count=470},
{name="minecraft:stained_glass",meta=9,label="Cyan Stained Glass",count=12052},
{name="minecraft:stained_glass",meta=11,label="Blue Stained Glass",count=14936},
{name="minecraft:glass",meta=0,label="Glass",count=2800},
{name="minecraft:gold_block",meta=0,label="Block of Gold",count=788},
{name="minecraft:sea_lantern",meta=0,label="Sea Lantern",count=6360},
{name="minecraft:concrete",meta=11,label="Blue Concrete",count=15312},
{name="minecraft:quartz_block",meta=2,label="Pillar Quartz Block",count=7697},
{name="minecraft:quartz_block",meta=0,label="Block of Quartz",count=38345},
{name="minecraft:concrete",meta=8,label="Light Gray Concrete",count=4607},
{name="minecraft:stained_glass",meta=3,label="Light Blue Stained Glass",count=1520},
{name="minecraft:stained_glass",meta=15,label="Black Stained Glass",count=1156},
{name="minecraft:concrete",meta=9,label="Cyan Concrete",count=691},
{name="minecraft:stained_glass",meta=10,label="Purple Stained Glass",count=3792},
}

end)()
palette[17]={name="minecraft:coal_block",meta=0,label="Block of Coal"}
local A={...};local cmd=A[1]or"help";local base="luna_single_host_state"
local S=C.load(base)
local supplyBase="luna_single_supply"
local function help()
 print("luna_host setup TURTLE_ID DOCK")
 print("luna_host peripherals | stores | addstores ALL")
 print("luna_host addstore NAME")
 print("luna_host condenser NAME ITEM@META (MK1)")
 print("luna_host run | status")
 print("Live dashboard: S=Start/resume, P=Pause, R=Refresh")
end
if cmd=="help" then help();return end
if cmd=="peripherals"then
 for _,n in ipairs(peripheral.getNames())do
  if M.inventory(n,true)then
   local ok,size=pcall(peripheral.call,n,"size");print(n.." ("..(ok and tostring(size)or"?").." slots)")
  end
 end
 return
end
if cmd=="setup" then
 assert(not S,"Host already bound: keep its checkpoint")
 local id=C.integer(A[2]);local pickup=A[3]
 assert(id and id>=0 and id~=os.getComputerID(),"Enter Turtle computer ID, not peripheral name")
 assert(pickup and not A[4],"Enter exactly one dock peripheral name")
 assert(not M.condenser(pickup),"Use a Crystal Chest for the dock")
 assert(M.inventory(pickup,true),"Dock inventory unavailable")
 assert(peripheral.call(pickup,"size")>=32,"Dock requires at least 32 slots")
 M.clearStage({pickup=pickup})
 S={seq=0,worker=id,pickup=pickup,sources={}};C.save(base,S)
 print("Host ID: "..os.getComputerID().." | Turtle: "..id);return
end
assert(S,"Run luna_host setup TURTLE_ID DOCK")
if cmd=="status" then print(textutils.serialize(S));local v=C.load(supplyBase);if v then print(textutils.serialize(v))end;return end
if cmd=="stores"then
 for n,r in pairs(S.sources)do print(n.." / "..tostring(r.target or (r.condenser and "MK2 outputs"or"inventory")))end
 print("Shared dock: "..S.pickup);return
end
local function add(n,target)
 assert(n and n~=S.pickup,"Cannot register dock chest as ordinary source")
 local rule=M.sourceRule(n,target)
 if rule.target then
  local known=false;for _,p in ipairs(palette)do if rule.target==p.name.."@"..p.meta then known=true end end
  assert(known,"MK1 target must be an Eclipse Luna material")
 end
 S.sources[n]=rule;C.save(base,S);print("Source added: "..n)
end
if cmd=="addstore" then add(A[2]);return end
if cmd=="condenser"then assert(M.condenser(A[2]),"Not a ProjectE condenser");add(A[2],A[3]);return end
if cmd=="addstores"then
 assert(A[2]=="ALL","Use ALL only for dedicated construction inventory network")
 for _,n in ipairs(peripheral.getNames())do
  if n~=S.pickup and not S.sources[n]and M.candidate(n)and M.inventory(n,true)then
   local ok,why=pcall(add,n)
   if not ok then print("Skipped "..n..": "..tostring(why))end
  end
 end
 return
end
assert(cmd=="run","Unknown command")
C.modem()
local supply=C.load(supplyBase)
local function persistSupply()
 -- Both copies must say READY before the worker is allowed to remove items.
 C.save(supplyBase,supply);C.save(supplyBase,supply)
end
local function supplyReply(m,status,detail,counts)
 rednet.send(S.worker,{kind="supply_reply",serial=m.serial,status=status,detail=detail,counts=counts},C.proto)
end
local function onSupply(m)
 assert(m.id=="ECLIPSE-ORBITAL-806005728"and type(m.serial)=="number"and m.serial>=1 and m.serial==math.floor(m.serial),"Invalid supply request")
 local slots,amount=M.makeManifest(m.need,palette)
 if not supply or m.serial>supply.serial then
  if supply then assert(supply.status=="READY","Previous batch not ready")end
  supply={seq=supply and supply.seq or 0,serial=m.serial,id=m.id,need=amount,status="PREP"}
  persistSupply()
 elseif m.serial<supply.serial then return
 else
  assert(m.id==supply.id and M.same(amount,supply.need),"Batch identity/manifest mismatch")
 end
 if supply.status=="READY"then
  local counts=M.validateDock(M.list(S.pickup),slots,true)
  supplyReply(m,"READY","Collect materials",counts);return
 end
 if supply.status=="PREP"then
  M.clearStage(S);supply.status="FILL";persistSupply()
 end
 local missing,counts=M.fill(S,slots)
 if next(missing)then
  local names={};for k,q in pairs(missing)do names[#names+1]=q.." x "..palette[k].label end
  supplyReply(m,"WAIT","Missing: "..table.concat(names,", "),counts)
 else
  assert(M.same(counts,amount),"Filled chest does not match manifest")
  supply.status="READY";persistSupply()
  supplyReply(m,"READY","Collect materials",counts)
 end
end
local lastSeen=nil
local function request(action)
 rednet.send(S.worker,{kind="command",action=action},C.proto)
end
local mon=peripheral.find("monitor")
if mon then pcall(mon.setTextScale,1)end
local buttons={}
local function draw(t)
 local w,h=t.getSize()
 local function row(y,s,fg,bg)
  if y>h or y<1 then return end
  t.setCursorPos(1,y);if t.isColor()then t.setTextColor(fg or colors.white);t.setBackgroundColor(bg or colors.black)end
  t.write((s..string.rep(" ",w)):sub(1,w))
 end
 local p=S.report or {}
 local done,total=p.done or 0,p.total or 135248
 local pct=total>0 and done/total or 0
 local online=lastSeen and os.clock()-lastSeen<8
 row(1,"  ECLIPSE LUNA | CONSTRUCTION CONTROL",colors.white,colors.blue)
 row(2," Worker "..S.worker.." | "..(online and "CONNECTED" or "WAITING / OFFLINE"),online and colors.lime or colors.orange)
 row(3," Status: "..(p.status or "Awaiting worker"),p.status=="BLOCKED" and colors.red or colors.cyan)
 row(4,(" %d / %d blocks   %.2f%%"):format(done,total,100*pct),colors.white)
 local bw=math.max(w-4,1);local filled=math.floor(bw*pct)
 row(5," ["..string.rep("=",filled)..string.rep("-",bw-filled).."]",colors.lime)
 row(6," Origin: "..C.pos(p.origin),colors.lightGray)
 row(7," Start:  "..C.pos(p.start),colors.lightGray)
 row(8," Turtle: "..C.pos(p.pos),colors.white)
 row(9," Last:   "..C.pos(p.last),colors.white)
 row(10," "..tostring(p.last and p.last.material or ""),colors.cyan)
 row(11," Fuel: "..tostring(p.fuel or "-").." | Run "..tostring(p.r or "-"),colors.yellow)
 local detail=tostring(p.detail or "")
 local y=12
 while #detail>0 and y<h-2 do row(y,detail:sub(1,w),colors.orange);detail=detail:sub(w+1);y=y+1 end
 if h>=3 then
  row(h-1," [S] START / RESUME  [P] PAUSE  [R] REFRESH",colors.white,colors.blue)
  row(h," Progress saved locally | GPS on worker",colors.lightGray)
 end
 if t==mon then buttons={line=h-1}end
end
local function refresh() draw(term);if mon then pcall(draw,mon)end end
local function receive()
 while true do
  local id,m=rednet.receive(C.proto)
  if id==S.worker and type(m)=="table" and m.kind=="supply" then
   local ok,why=pcall(onSupply,m);if not ok then supplyReply(m,"ERROR",tostring(why))end
  elseif id==S.worker and type(m)=="table" and m.kind=="status" and type(m.done)=="number" and type(m.total)=="number" and type(m.seq)=="number" and m.done>=0 and m.done<=m.total then
   local p=S.report
   if not p or (p.id==m.id and p.origin.x==m.origin.x and p.origin.y==m.origin.y and p.origin.z==m.origin.z and m.seq>=p.seq and m.done>=p.done) then
    lastSeen=os.clock()
    -- Persist confirmed progress; movement reports without a new checkpoint
    -- are display-only until a new committed block or status arrives.
    if not p or m.seq>p.seq then S.report=m;C.save(base,S)
    else S.report=m end
    refresh()
   end
  end
 end
end
local function controls()
 while true do
  local e,a,x,y=os.pullEvent()
  if e=="char" then
   a=a:lower()
   if a=="s" then request("start")elseif a=="p"then request("pause")elseif a=="r"then request("status")end
  elseif e=="monitor_touch" and mon and y==buttons.line then
   if x<=19 then request("start")elseif x<=30 then request("pause")else request("status")end
  end
 end
end
local function timer()
 while true do refresh();request("status");sleep(2)end
end
if rawget(_G,"LUNA_HOST_TEST") then return {onSupply=onSupply,getSupply=function()return supply end}end
parallel.waitForAny(receive,controls,timer)
