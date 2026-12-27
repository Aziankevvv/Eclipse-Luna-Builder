-- Shared-dock fleet control. One durable transit/dock lease at any time.
local C=(function()
-- Eclipse Luna Orbital | CC:Tweaked 1.89.2, Minecraft 1.12.2
local C={proto="eclipse.luna.builder.fleet.v1"}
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
local F=(function()
local F={}
local bounds={
 [1]={0,226},
 [2]={0,113,226},
 [3]={0,97,130,226},
 [4]={0,86,113,141,226},
 [5]={0,70,104,123,157,226},
 [6]={0,55,97,113,130,172,226},
 [7]={0,48,91,107,120,136,179,226},
 [8]={0,44,86,101,113,126,141,183,226},
}

function F.range(n,i)
 assert(bounds[n] and i>=1 and i<=n and i==math.floor(i),"Invalid sector")
 return bounds[n][i],bounds[n][i+1]-1
end
function F.park(o,n,i,anchor)
 local a,b=F.range(n,i)
 if anchor then return {x=anchor.x+2*((i-1)%2),y=anchor.y,z=anchor.z+2*math.floor((i-1)/2)}end
 return {x=o.x+math.floor((a+b)/2),y=o.y+64,z=o.z-2}
end
-- Extract disjoint x sectors, excluding the exact already committed global
-- prefix. Preserve the original bottom-up serpentine route and item metadata.
function F.partition(B,n,index,prefix)
 local a,b=F.range(n,index)
 assert(type(prefix)=="number" and prefix>=0 and prefix<=B.total and prefix==math.floor(prefix),"Invalid completed prefix")
 local out,counts,total,global,hash={}, {},0,0,0
 for i=1,#B.runs,10 do
  local s=B.runs:sub(i,i+9)
  local y,z,x,num,k=tonumber(s:sub(1,2),16),tonumber(s:sub(3,4),16),tonumber(s:sub(5,6),16),tonumber(s:sub(7,8),16),tonumber(s:sub(9,10),16)
  local row=y%2==0 and z or B.l-1-z;local d=row%2==0 and 1 or -1
  local low=math.max(0,prefix-global,d==1 and a-x or x-b)
  local high=math.min(num-1,d==1 and b-x or x-a)
  if low<=high then
   local count=high-low+1
   local v={y,z,x+d*low,count,k}
   out[#out+1]=("%02x%02x%02x%02x%02x"):format(v[1],v[2],v[3],v[4],v[5])
   for _,byte in ipairs(v)do hash=(hash*131+byte)%2147483647 end
   counts[k]=(counts[k]or 0)+count;total=total+count
  end
  global=global+num
  if i%20480==1 then sleep(0)end
 end
 assert(global==B.total,"Invalid global blueprint")
 B.runs=table.concat(out);B.checksum=hash;B.total=total
 for k,p in ipairs(B.palette)do p.count=counts[k]or 0 end
 return B
end
return F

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
local A={...};local cmd=A[1]or"help";local base="luna_fleet_host_state"
local S=C.load(base)
local function help()
 print("luna_fleet_host setup PREFIX ID1 ID2 ... ID8")
 print("luna_fleet_host positions | stores | run | status")
 print("luna_fleet_host parkbase X Y Z (before first start)")
 print("Dashboard S=start all P=pause all R=refresh; 1-8 details; 0 dock.")
 print("Never release a lease manually while its Turtle is away.")
end
if cmd=="help"then help();return end
if cmd=="setup"then
 assert(not S,"Fleet already configured; keep progress")
 local old=assert(C.load("luna_single_host_state"),"Configure SingleDock host first")
 local prefix=C.integer(A[2])
 assert(old.report and old.report.status=="DOCKED" and prefix==old.report.done,"Original Turtle must report DOCKED; use its exact saved block count")
 assert(old.report.id=="ECLIPSE-ORBITAL-806005728","Wrong blueprint")
 local count=#A-2;assert(count>=2 and count<=8,"2 to 8 distinct Turtle IDs required")
 assert(M.inventory(old.pickup,true),"Shared dock unavailable")
 local o=old.report.origin;local dock=old.report.start
 assert(o.y+66<=255 and dock.x<=o.x-2,"No safe transit clearance")
 local ids={};local seen={}
 for i=1,count do local id=C.integer(A[i+2]);assert(id and id>=0 and id~=os.getComputerID()and not seen[id],"Invalid or duplicate Turtle ID");ids[i]=id;seen[id]=true end
 S={seq=0,prefix=prefix,count=count,ids=ids,origin=o,dock=dock,pickup=old.pickup,sources=old.sources,lastReleased={},reports={}}
 C.save(base,S);C.save(base,S)
 print("Fleet configured. Use luna_fleet_host positions");return
end
assert(S,"Run fleet setup first")
local function indexOf(id)for i,n in ipairs(S.ids)do if id==n then return i end end end
local function positions()
 for i,id in ipairs(S.ids)do local a,b=F.range(S.count,i);print(("%d: ID %d | X %d-%d"):format(i,id,S.origin.x+a,S.origin.x+b));print("  Park "..C.pos(F.park(S.origin,S.count,i,S.parkBase)))end
 print("Shared dock "..C.pos(S.dock))
end
if cmd=="parkbase"then
 assert(not S.lease and not next(S.lastReleased),"Do not change parks after fleet transit has begun")
 for _,p in pairs(S.reports)do assert(p.done==0 and (p.status=="READY"or p.status=="PAUSED"),"Fleet has already begun construction")end
 local x,y,z=C.integer(A[2]),C.integer(A[3]),C.integer(A[4])
 assert(x and y and z,"Usage: luna_fleet_host parkbase X Y Z")
 local anchor={x=x,y=y,z=z}
 for i=1,S.count do
  local p=F.park(S.origin,S.count,i,anchor)
  assert(p.x<=S.origin.x-2 and p.y>=1 and p.y<=S.origin.y+64,"Compact parks must be west of build and below flight plane")
  assert(p.x~=S.dock.x or p.z~=S.dock.z,"Park intersects the dock's vertical flight column")
 end
 S.parkBase=anchor;S.reports={};C.save(base,S);C.save(base,S)
 positions();return
end
if cmd=="positions"then positions();return end
if cmd=="status"then print(textutils.serialize(S));return end
if cmd=="stores"then for n,r in pairs(S.sources)do print(n.." "..tostring(r.target or "stock"))end;print(S.pickup);return end
assert(cmd=="run","Unknown command")
C.modem()
local function persist() C.save(base,S);C.save(base,S) end
local lastSeen,queue,queued={},{},{}
local function reply(id,m) rednet.send(id,m,C.proto) end
local function removeQueue(id)
 queued[id]=nil
 for i=#queue,1,-1 do if queue[i]==id then table.remove(queue,i)end end
end
local function onMessage(id,m)
 local idx=indexOf(id);if not idx or type(m)~="table"then return end
 if S.parkBase and m.kind~="config"then
  local p=F.park(S.origin,S.count,idx,S.parkBase)
  local q=m.park
  assert(type(q)=="table"and q.x==p.x and q.y==p.y and q.z==p.z,"Turtle must setup or repark at its new position")
 end
 if m.kind=="config"then
  reply(id,{kind="config_reply",index=idx,count=S.count,prefix=S.prefix,origin=S.origin,dock=S.dock,park=F.park(S.origin,S.count,idx,S.parkBase)})
  return
 elseif m.kind=="status"then
  if type(m.done)=="number"and type(m.total)=="number"and m.done>=0 and m.done<=m.total and m.prefix==S.prefix and m.index==idx then
   local prior=S.reports[id]
   if not prior or m.seq>=prior.seq and m.done>=prior.done then
    S.reports[id]=m;lastSeen[id]=os.clock()
    if not prior or prior.status~=m.status or m.done-prior.done>=128 then C.save(base,S)end
   end
  end
  return
 end
 assert(m.pickupVersion==2,"Update luna_fleet_worker.lua before using the dock")
 local serial=C.integer(m.serial);assert(serial and serial>=1,"Invalid trip serial")
 local released=S.lastReleased[id]or 0
 if m.kind=="lease"then
  if serial<=released then removeQueue(id);reply(id,{kind="lease_reply",serial=serial,status="RELEASED"});return end
  if not S.lease then
   if not queued[id]then queue[#queue+1]=id;queued[id]=os.clock()else queued[id]=os.clock()end
   while queue[1]and os.clock()-(queued[queue[1]]or 0)>20 do removeQueue(queue[1])end
   if queue[1]==id then
    -- Do not dispatch a new worker toward an unloaded/disconnected chest.
    local accessible=pcall(M.list,S.pickup)
    if not accessible then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Shared chest unavailable; waiting for network"});return end
    removeQueue(id);S.lease={id=id,serial=serial};S.supply=nil;persist()
   end
  elseif S.lease.id~=id then
   if not queued[id]then queue[#queue+1]=id end;queued[id]=os.clock()
  end
  local ok=S.lease and S.lease.id==id and S.lease.serial==serial
  reply(id,{kind="lease_reply",serial=serial,status=ok and"GRANTED"or"WAIT"});return
 elseif m.kind=="recover"then
  assert(S.lease and S.lease.id==id and S.lease.serial==serial,"No matching dock lease")
  local p=S.reports[id]
  assert(p and(p.status=="PAUSED"or p.status=="BLOCKED")and p.pos and p.pos.x==S.dock.x and p.pos.y==S.dock.y and p.pos.z==S.dock.z,"Pause lease owner directly above the dock first")
  local _,amount=M.makeManifest(m.need,palette)
  assert(S.supply and M.same(S.supply.need,amount),"No matching saved material request")
  -- The operator explicitly requested recovery from the paused worker after
  -- it returned its inventory. Re-archive leftovers and stage only on resume.
  S.supply.status="PREP";persist()
  reply(id,{kind="recover_reply",serial=serial,status="OK"});return
 elseif m.kind=="release"then
  if serial<=released then reply(id,{kind="release_reply",serial=serial,status="OK"});return end
  assert(S.lease and S.lease.id==id and S.lease.serial==serial,"No matching transit lease")
  assert(not S.supply or S.supply.status=="READY","Pending material batch")
  local contents=M.list(S.pickup)
  -- Final-return trips leave returns in low slots, archive before releasing.
  if not S.supply then M.clearStage(S)else for i=1,16 do assert(not contents[i],"Staged materials still in dock")end end
  S.lastReleased[id]=serial;S.lease=nil;S.supply=nil;persist()
  reply(id,{kind="release_reply",serial=serial,status="OK"});return
 elseif m.kind=="supply"then
  assert(S.lease and S.lease.id==id and S.lease.serial==serial,"No matching dock lease")
  local slots,amount=M.makeManifest(m.need,palette)
  if not S.supply then S.supply={need=amount,status="PREP"};persist()
  else assert(M.same(amount,S.supply.need),"Supply manifest changed")end
  if S.supply.status=="READY"then
   reply(id,{kind="supply_reply",serial=serial,status="READY",counts=M.validateDock(M.list(S.pickup),slots,true)});return
  end
  if S.supply.status=="PREP"then M.clearStage(S);S.supply.status="FILL";persist()end
  local missing,counts=M.fill(S,slots)
  if next(missing)then
   local names={};for k,q in pairs(missing)do names[#names+1]=q.." x "..palette[k].label end
   reply(id,{kind="supply_reply",serial=serial,status="WAIT",detail=table.concat(names,", "),counts=counts})
  else
   assert(M.same(counts,amount),"Supply mismatch");S.supply.status="READY";persist()
   reply(id,{kind="supply_reply",serial=serial,status="READY",counts=counts})
  end
 end
end
local selectedID=nil
local mon=peripheral.find("monitor");if mon then pcall(mon.setTextScale,1)end
local function draw(t)
 local w,h=t.getSize()
 local function row(y,s,fg,bg)
  if y<1 or y>h then return end
  t.setCursorPos(1,y);if t.isColor()then t.setTextColor(fg or colors.white);t.setBackgroundColor(bg or colors.black)end
  t.write((s..string.rep(" ",w)):sub(1,w))
 end
 local total,ready=S.prefix,0
 for _,id in ipairs(S.ids)do local p=S.reports[id];if p then total=total+p.done;if p.status=="COMPLETE"then ready=ready+1 end end end
 row(1," ECLIPSE LUNA | FLEET CONTROL",colors.white,colors.blue)
 row(2,("%d / 135248 blocks (%.2f%%)"):format(total,100*total/135248),colors.lime)
 row(3," Dock: "..(S.lease and("Turtle "..S.lease.id)or"AVAILABLE").." | Complete "..ready.."/"..S.count,colors.yellow)
 for y=4,h-2 do row(y,"")end
 for i,id in ipairs(S.ids)do
  local p=S.reports[id]or{};local online=lastSeen[id]and os.clock()-lastSeen[id]<10
  row(i+4,("%d [%d] %s %d/%d"):format(i,id,online and(p.pickupVersion==2 and(p.status or "READY")or"UPDATE NEEDED")or"OFFLINE",p.done or 0,p.total or 0),online and(p.status=="BLOCKED"and colors.red or colors.cyan)or colors.orange)
 end
 local detailID=selectedID or(S.lease and S.lease.id)
 local p=detailID and S.reports[detailID]
 if p then
  local y=S.count+5
  if y<=h-2 then row(y," Turtle "..detailID.." GPS: "..C.pos(p.pos),colors.lightGray);y=y+1 end
  local detail=tostring(p.detail or p.status or "");while #detail>0 and y<=h-2 do row(y,detail:sub(1,w),p.status=="BLOCKED"and colors.red or colors.yellow);detail=detail:sub(w+1);y=y+1 end
 end
 row(h-1," [S] START ALL  [P] PAUSE ALL  [R] STATUS",colors.white,colors.blue)
 row(h," [1-8] WORKER DETAILS  [0] DOCK DETAILS",colors.lightGray)
end
local function refresh()draw(term);if mon then pcall(draw,mon)end end
local function all(action)for _,id in ipairs(S.ids)do reply(id,{kind="command",action=action})end end
local function handleMessage(id,m)
 if not indexOf(id)or type(m)~="table"then return end
 local ok,err=pcall(onMessage,id,m)
 if not ok then
  local kind=({lease="lease_reply",supply="supply_reply",release="release_reply",recover="recover_reply"})[m.kind]
  if kind then
   local msg=tostring(err)
   -- The saved PREP/FILL/READY phases and the physical stage remain the
   -- source of truth. If only reading the shared chest failed, retry the same
   -- operation after it reconnects. Never clear or bypass the exclusive lease.
   local transient=m.kind~="recover"and msg:find("Cannot list "..S.pickup,1,true)~=nil
   reply(id,{kind=kind,serial=m.serial,status=transient and"WAIT"or"ERROR",detail=transient and("Shared chest unavailable: "..S.pickup.."; retrying")or msg})
  end
 end
end
local function receive()
 while true do local id,m=rednet.receive(C.proto);handleMessage(id,m)end
end
local function controls()
 while true do local e,a,x,y=os.pullEvent()
  if e=="char"then a=a:lower();if a=="s"then all("start")elseif a=="p"then all("pause")elseif a=="r"then all("status")elseif a=="0"then selectedID=nil;refresh()elseif tonumber(a)and S.ids[tonumber(a)]then selectedID=S.ids[tonumber(a)];refresh()end
  elseif e=="monitor_touch"and mon then local _,h=mon.getSize();if y==h-1 then if x<=16 then all("start")elseif x<=30 then all("pause")else all("status")end elseif y>=5 and y<=4+S.count then selectedID=S.ids[y-4];refresh()end end
 end
end
local function timer()while true do refresh();all("status");sleep(2)end end
if rawget(_G,"LUNA_FLEET_TEST")then return {onMessage=handleMessage,state=function()return S end}end
parallel.waitForAny(receive,controls,timer)
