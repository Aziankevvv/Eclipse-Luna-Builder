-- 3x3 chunk convoy host. All eight workers share a single dock and a
-- durable barrier at every movement segment and construction phase.
local C=(function()
-- Eclipse Luna Orbital | CC:Tweaked 1.89.2, Minecraft 1.12.2
local C={proto="eclipse.luna.builder.group.v1"}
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
-- CC:Tweaked 1.89.2 rejects repeated table references, even acyclic ones.
-- Serialize an independent tree when a checkpoint contains shared values;
-- still reject genuine cycles rather than dropping checkpoint data.
function C.serialize(v)
 local ok,s=pcall(textutils.serialize,v)
 if ok then return s end
 if not tostring(s):find("Cannot serialize table with recursive entries",1,true)then error(s,0)end
 local stack={}
 local function copy(x)
  if type(x)~="table"then return x end
  assert(not stack[x],"Cyclic checkpoint; refusing unsafe save")
  stack[x]=true;local out={}
  for k,y in pairs(x)do out[copy(k)]=copy(y)end
  stack[x]=nil;return out
 end
 return textutils.serialize(copy(v))
end
function C.save(base,v)
 v.seq=(v.seq or 0)+1
 local dst=base..(v.seq%2==1 and ".a" or ".b")
 local s=C.serialize(v)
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
local U=(function()
-- Byte-checked update from this project's fixed public release URL.
local U={url="https://raw.githubusercontent.com/Aziankevvv/Eclipse-Luna-Builder/main/Group/Turtle/luna_group_worker.lua"}
function U.hash(data)
 local h=0
 for i=1,#data do h=(h*131+data:byte(i))%2147483647;if i%16384==0 then sleep(0)end end
 return h
end
function U.download(url,C)
 assert(url==U.url,"Unsupported update source")
 assert(http and http.get,"HTTP unavailable")
 local h,e=http.get(url,nil,true);assert(h,"Download failed: "..tostring(e))
 local data=h.readAll();h.close()
 assert(type(data)=="string"and #data>100000 and #data<900000 and data:find("3x3 group worker",1,true),"Invalid group worker download")
 assert(load(data,"@luna_group_update"),"New worker has invalid Lua")
 return data,U.hash(data)
end
function U.read(path)
 local f=assert(fs.open(path,"rb"),"Cannot read "..path);local s=f.readAll()or "";f.close();return s
end
function U.write(path,data)
 local f=assert(fs.open(path,"wb"),"Cannot write "..path)
 for i=1,#data,8192 do f.write(data:sub(i,i+8191));sleep(0)end
 f.close()
 local saved=U.read(path)
 assert(saved==data,"Write verification failed for "..path.." ("..#saved.."/"..#data.." bytes)")
end
function U.install(C,data,hash,path)
 if not fs.exists(path)and fs.exists(path..".lua")then path=path..".lua"end
 local name=fs.getName(path)
 assert(name=="luna_fleet_worker.lua"or name=="luna_group_worker.lua","Unexpected worker filename")
 assert(U.hash(data)==hash,"Download checksum mismatch")
 if U.read(path)==data then return false end
 local tmp,backup=path..".update",path..".previous"
 assert(not fs.exists(backup),"Prior update backup exists; inspect before retry")
 if fs.exists(tmp)then fs.delete(tmp)end
 if fs.getFreeSpace then local free=fs.getFreeSpace(path);assert(free=="unlimited"or free>=#data+2048,"Not enough free space for safe update: "..tostring(free).." bytes")end
 U.write(tmp,data);assert(U.hash(U.read(tmp))==hash,"Staged checksum mismatch")
 -- The known default startup can restore a verified staged worker or backup
 -- if power is interrupted between the two rename operations.
 local boot="startup.lua"
 if fs.exists(boot)then
  local original=U.read(boot)
  local basic='sleep(5)\nwhile true do\n shell.run("'..name:gsub("%.lua$","")..'","auto")\n sleep(10)\nend\n'
  if original==basic or original==basic:sub(1,-2) then
   local recovery='local p='..string.format("%q",path)..'\nlocal old=p..".previous"\nlocal stage=p..".update"\nif not fs.exists(p) then\n if fs.exists(old) then fs.move(old,p) end\nend\nif fs.exists(p) and fs.exists(old) then fs.delete(old) end\nif fs.exists(p) and fs.exists(stage) then fs.delete(stage) end\n'
   assert(not fs.exists(boot..".previous"),"Startup backup already exists")
   U.write(boot..".update",recovery..basic)
   fs.move(boot,boot..".previous")
   local ok,err=pcall(fs.move,boot..".update",boot)
   if not ok then if not fs.exists(boot)then fs.move(boot..".previous",boot)end;error(err,0)end
   fs.delete(boot..".previous")
  end
 end
 fs.move(path,backup)
 local ok,err=pcall(fs.move,tmp,path)
 if not ok then
  if not fs.exists(path)and fs.exists(backup)then fs.move(backup,path)end
  error(err,0)
 end
 if U.read(path)~=data then
  fs.delete(path);fs.move(backup,path);error("New file verification failed; original restored",0)
 end
 fs.delete(backup)
 return true
end
return U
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
    if type(slot)=="number"and ((n~=cfg.pickup and not rule.staging) or slot>16) and key and type(it.count)=="number"and it.count>0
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
local preferred={}
local function fillFrom(cfg,slots,idx)
 local dock=M.list(cfg.pickup);M.validateDock(dock,slots)
 local missing={}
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
    if got>0 and s.name~=cfg.pickup and cfg.sources[s.name]and not cfg.sources[s.name].staging then preferred[w.key]=s.name end
   end
  end
  if still>0 then missing[w.k]=(missing[w.k]or 0)+still end
 end
 local counts=M.validateDock(M.list(cfg.pickup),slots)
 return missing,counts
end
-- Try the last successful resource inventories and all available return
-- stock first. Never cache item counts or slot locations across attempts.
function M.fill(cfg,slots)
 local sources={}
 for n,r in pairs(cfg.sources or {})do if r.staging then sources[n]=r end end
 for _,w in ipairs(slots)do local n=preferred[w.key];if n and cfg.sources[n]then sources[n]=cfg.sources[n]end end
 local fast={pickup=cfg.pickup,sources=sources}
 local missing,counts=fillFrom(cfg,slots,M.sourceIndex(fast))
 if next(missing)then return fillFrom(cfg,slots,M.sourceIndex(cfg))end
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
local G=(function()
local G={prefix=526,modX=6,modZ=8,jobs={
 {rx=1,rz=0,wave=1,counts={0,0,11,151,235,308,388,620}},
 {rx=1,rz=0,wave=2,counts={0,0,0,0,0,0,0,549}},
 {rx=2,rz=0,wave=1,counts={776,740,792,704,745,752,791,715}},
 {rx=2,rz=0,wave=2,counts={467,520,605,655,550,624,499,517}},
 {rx=2,rz=0,wave=3,counts={0,0,32,38,70,0,0,0}},
 {rx=3,rz=0,wave=1,counts={694,356,285,216,96,0,0,0}},
 {rx=3,rz=0,wave=2,counts={193,0,0,0,0,0,0,0}},
 {rx=4,rz=1,wave=1,counts={652,589,247,119,14,0,0,0}},
 {rx=4,rz=1,wave=2,counts={219,0,0,0,0,0,0,0}},
 {rx=3,rz=1,wave=1,counts={74,159,238,328,488,648,655,677}},
 {rx=3,rz=1,wave=2,counts={0,0,0,0,0,0,62,229}},
 {rx=2,rz=1,wave=1,counts={548,616,700,734,807,620,565,571}},
 {rx=2,rz=1,wave=2,counts={345,583,566,647,558,507,559,146}},
 {rx=2,rz=1,wave=3,counts={0,0,239,399,543,124,0,0}},
 {rx=2,rz=1,wave=4,counts={0,0,0,94,39,0,0,0}},
 {rx=1,rz=1,wave=1,counts={732,650,611,418,295,213,114,206}},
 {rx=1,rz=1,wave=2,counts={98,51,0,0,0,0,0,0}},
 {rx=0,rz=1,wave=1,counts={0,0,0,34,163,361,650,632}},
 {rx=0,rz=1,wave=2,counts={0,0,0,0,0,0,9,313}},
 {rx=0,rz=2,wave=1,counts={0,751,798,844,833,696,769,769}},
 {rx=0,rz=2,wave=2,counts={0,589,580,568,648,736,586,633}},
 {rx=0,rz=2,wave=3,counts={0,0,356,288,170,81,164,254}},
 {rx=1,rz=2,wave=1,counts={882,754,675,432,432,470,741,799}},
 {rx=1,rz=2,wave=2,counts={654,585,247,0,0,0,611,591}},
 {rx=1,rz=2,wave=3,counts={251,361,0,0,0,0,729,621}},
 {rx=1,rz=2,wave=4,counts={0,0,0,0,0,0,407,565}},
 {rx=2,rz=2,wave=1,counts={839,872,761,715,829,762,867,823}},
 {rx=2,rz=2,wave=2,counts={530,695,844,773,735,719,691,413}},
 {rx=2,rz=2,wave=3,counts={479,572,376,501,375,568,594,572}},
 {rx=2,rz=2,wave=4,counts={461,193,0,0,0,0,250,533}},
 {rx=3,rz=2,wave=1,counts={793,624,432,432,432,681,798,844}},
 {rx=3,rz=2,wave=2,counts={582,553,0,0,0,656,580,568}},
 {rx=3,rz=2,wave=3,counts={566,634,0,0,0,15,356,288}},
 {rx=3,rz=2,wave=4,counts={661,3,0,0,0,0,0,0}},
 {rx=3,rz=2,wave=5,counts={12,0,0,0,0,0,0,0}},
 {rx=4,rz=2,wave=1,counts={833,695,771,769,882,760,666,0}},
 {rx=4,rz=2,wave=2,counts={581,731,584,695,654,590,136,0}},
 {rx=4,rz=2,wave=3,counts={237,87,164,192,251,314,0,0}},
 {rx=4,rz=3,wave=1,counts={636,585,318,241,79,0,0,0}},
 {rx=4,rz=3,wave=2,counts={330,73,0,0,0,0,0,0}},
 {rx=3,rz=3,wave=1,counts={70,63,190,280,408,638,657,668}},
 {rx=3,rz=3,wave=2,counts={0,0,0,0,0,0,60,354}},
 {rx=2,rz=3,wave=1,counts={535,583,704,791,762,623,540,576}},
 {rx=2,rz=3,wave=2,counts={402,562,640,593,515,494,570,214}},
 {rx=2,rz=3,wave=3,counts={0,76,198,522,502,164,37,0}},
 {rx=2,rz=3,wave=4,counts={0,0,0,1,203,0,0,0}},
 {rx=1,rz=3,wave=1,counts={671,641,560,363,247,159,20,259}},
 {rx=1,rz=3,wave=2,counts={224,60,0,0,0,0,0,0}},
 {rx=0,rz=3,wave=1,counts={0,0,0,150,258,430,710,647}},
 {rx=0,rz=3,wave=2,counts={0,0,0,0,0,0,20,420}},
 {rx=1,rz=4,wave=1,counts={0,0,62,206,283,362,482,637}},
 {rx=1,rz=4,wave=2,counts={0,0,0,0,0,0,0,603}},
 {rx=2,rz=4,wave=1,counts={801,760,821,737,789,790,783,766}},
 {rx=2,rz=4,wave=2,counts={464,553,539,589,542,644,558,486}},
 {rx=2,rz=4,wave=3,counts={49,14,121,125,86,0,18,78}},
 {rx=3,rz=4,wave=1,counts={657,452,333,264,176,10,0,0}},
 {rx=3,rz=4,wave=2,counts={270,0,0,0,0,0,0,0}},
}}

function G.region(origin,job)
 local j=assert(G.jobs[job]);return {x=origin.x-origin.x%16+j.rx*48,z=origin.z-origin.z%16+j.rz*48}
end
function G.formation(origin,job,i)
 local r=G.region(origin,job)
 local bank=math.floor((i-1)/8);local j=(i-1)%8
 return {x=r.x+18+4*bank+2*(j%2),z=r.z+18+2*math.floor(j/2)}
end
function G.strip(origin,job,i)
 local r=G.region(origin,job);return r.x+(i-1)*6,r.x+i*6-1,r.z,r.z+47
end
-- Four-wide cruise formation. Every row occupies its own altitude;
-- individual flight lanes are reserved for all horizontal re-forming.
function G.rowPosition(origin,phase,i)
 local row=math.floor((i-1)/4)
 local across=2*((i-1)%4)-3
 local along=(12-4*row)*phase.dir
 if phase.axis=="x"then return phase.cx+along,origin.y+65+row,phase.cz+across end
 return phase.cx+across,origin.y+65+row,phase.cz+along
end
local function rowSteps(origin,parks,job)
 local a={x=parks[1].x+6,z=parks[1].z+5}
 local r=G.region(origin,job);local b={x=r.x+24,z=r.z+24}
 local s={{kind="LOAD"},{kind="UP"}}
 local function travel(from,to)
  local x,z=from.x,from.z
  for _,axis in ipairs({"x","z"})do
   local goal=to[axis];local n=axis=="x"and x or z
   if goal~=n then
    local dir=goal>n and 1 or -1
    local function phase(kind)s[#s+1]={kind=kind,cx=x,cz=z,axis=axis,dir=dir}end
    phase("ROW_FORM");phase("ROW_HEIGHT")
    while n~=goal do
     n=n+dir*math.min(8,math.abs(goal-n));if axis=="x"then x=n else z=n end
     phase("ROW_MOVE")
    end
    phase("ROW_LANES")
   end
  end
 end
 travel(a,b)
 s[#s+1]={kind="ALIGN"};s[#s+1]={kind="DOWN"};s[#s+1]={kind="BUILD"};s[#s+1]={kind="UPBACK"}
 travel(b,a)
 s[#s+1]={kind="PARK_ALIGN"};s[#s+1]={kind="PARK"};return s
end
-- 64 workers: 16 X lanes (one per park column), four Z lanes
-- (one per park row). Parallel eight-block barriers on each axis.
-- At the site, four cohorts of sixteen align below the holding plane
-- and descend into disjoint work rectangles, then build together.
function G.cruise64(origin,park,axis)
 return origin.y+67+(axis=="x"and (park.x-(origin.x-22))/2 or (park.z-(origin.z-8))/2)
end
function G.align64(origin,index)return origin.y+67+(index-1)%16 end
function G.cohort64(index)return math.floor((index-1)/16)+1 end
function G.translation64(origin,anchor,job)
 local r=G.region(origin,job)
 return r.x+18-anchor.x,r.z+18-anchor.z
end
-- Route all work rectangles concurrently. A path is an L-shaped set of
-- horizontal block columns: intersecting paths during the same axis leg
-- must use different heights. A barrier separates the X and Z legs.
-- DSATUR colors this conflict graph; disjoint paths may share a height.
-- Work anchors sit inside disjoint rectangles, so final repositioning
-- to actual first/last blueprint blocks is collision-free.
local parallelCache={}
local function segment(x,z,tx,tz)
 return {math.min(x,tx),math.max(x,tx),math.min(z,tz),math.max(z,tz)}
end
local function overlaps(a,b)
 return a[1]<=b[2]and b[1]<=a[2]and a[3]<=b[4]and b[3]<=a[4]
end
function G.parallel64(origin,parks,job)
 if #parks~=64 then return nil end
 local c=parallelCache
 if c.job==job and c.origin==origin and c.parks==parks then return c.routes end
 local tx,tz=G.translation64(origin,parks[1],job)
 local r=G.region(origin,job)
 local routes,adj,degree,saturation,color={}, {}, {}, {}, {}
 local n=0
 for i=1,64 do
  local a=G.rect64[job][i]
  if a then
   local x,z=parks[i].x+tx,parks[i].z+tz
   local qx,qz=r.x+math.floor((a[2]+a[3])/2),r.z+math.floor((a[4]+a[5])/2)
   routes[i]={x=qx,z=qz,parts={segment(x,z,qx,z),segment(qx,z,qx,qz)}}
   adj[i]={};degree[i]=0;saturation[i]={};n=n+1
  end
 end
 for i=1,64 do if routes[i]then
  for j=i+1,64 do if routes[j]then
   local a,b=routes[i].parts,routes[j].parts
   if overlaps(a[1],b[1])or overlaps(a[2],b[2])then
    adj[i][#adj[i]+1]=j;adj[j][#adj[j]+1]=i;degree[i]=degree[i]+1;degree[j]=degree[j]+1
   end
  end end
 end end
 for _=1,n do
  local best,sat,deg
  for i=1,64 do if routes[i]and not color[i]then
   local count=0;for _ in pairs(saturation[i])do count=count+1 end
   if not best or count>sat or count==sat and degree[i]>deg then best,sat,deg=i,count,degree[i]end
  end end
  local k=1;while saturation[best][k]do k=k+1 end
  -- Y225..253 at origin Y160: above every construction block and
  -- below the former holding plane. Fail safely to legacy cohorts if
  -- an unexpected geometry ever needs more available heights.
  if k>29 or origin.y+64+k>253 then parallelCache={job=job,origin=origin,parks=parks};return nil end
  color[best]=k;routes[best].y=origin.y+64+k
  for _,j in ipairs(adj[best])do saturation[j][k]=true end
 end
 for _,q in pairs(routes)do q.parts=nil end
 parallelCache={job=job,origin=origin,parks=parks,routes=routes}
 return routes
end
local function steps64(origin,parks,job,parallelRoutes)
 local tx,tz=G.translation64(origin,parks[1],job)
 local s={{kind="LOAD"},{kind="XLANE"}}
 local dx,dz=0,0
 local function travel(axis,goal)
  local v=axis=="x"and dx or dz
  while v~=goal do
   v=v+(goal>v and 1 or -1)*math.min(8,math.abs(goal-v))
   if axis=="x"then dx=v else dz=v end
   s[#s+1]={kind="MOVE64",dx=dx,dz=dz,axis=axis}
  end
 end
 travel("x",tx);s[#s+1]={kind="ZLANE"};travel("z",tz)
 if parallelRoutes then
  s[#s+1]={kind="ALIGN_LANES"}
  s[#s+1]={kind="ALIGN_X"}
  s[#s+1]={kind="ALIGN_Z"}
  s[#s+1]={kind="ALIGN_TARGET"}
  s[#s+1]={kind="DOWN"}
  s[#s+1]={kind="BUILD"}
  s[#s+1]={kind="UPBACK"}
  s[#s+1]={kind="ALIGN_RETURN"}
  s[#s+1]={kind="RETURN_Z",dx=tx,dz=tz}
  s[#s+1]={kind="RETURN_X",dx=tx,dz=tz}
 else
  s[#s+1]={kind="HOLD64"}
  for c=1,4 do
   s[#s+1]={kind="ALIGN64_LANE",cohort=c}
   s[#s+1]={kind="ALIGN64",cohort=c}
   s[#s+1]={kind="DOWN",cohort=c}
  end
  s[#s+1]={kind="BUILD"}
  for c=1,4 do
   s[#s+1]={kind="UPBACK",cohort=c}
   s[#s+1]={kind="ALIGNBACK64",cohort=c,dx=tx,dz=tz}
   s[#s+1]={kind="HOLD64",cohort=c}
  end
 end
 s[#s+1]={kind="ZLANE"};travel("z",0)
 s[#s+1]={kind="XLANE"};travel("x",0)
 s[#s+1]={kind="PARK"};return s
end
-- Merge only contiguous straight MOVE64 segments. The stored wave
-- schedule selects this mode once, never during an in-flight wave.
function G.pacedSteps(raw)
 local out,dx,dz={},0,0;local i=1
 while i<=#raw do
  local p=raw[i]
  if p.kind=="MOVE64"then
   local axis=p.axis;local first,last=i,i
   while raw[last+1]and raw[last+1].kind=="MOVE64"and raw[last+1].axis==axis do last=last+1 end
   local q=raw[last];local n=math.abs((axis=="x"and q.dx or q.dz)-(axis=="x"and dx or dz))
   local dir=(axis=="x"and q.dx-dx or q.dz-dz)>0 and 1 or -1
   assert(n>0,"Empty cruise run")
   out[#out+1]={kind="MOVE64",axis=axis,dx=q.dx,dz=q.dz,startDx=dx,startDz=dz,length=n,dir=dir,paced=true}
   dx,dz=q.dx,q.dz;i=last+1
  else out[#out+1]=p;i=i+1 end
 end
 return out
end
function G.steps(origin,parks,job,rowsFrom,parallel64From,paceFrom)
 if #parks==64 then
  local routes=parallel64From and job>=parallel64From and G.parallel64(origin,parks,job)
  local raw=steps64(origin,parks,job,routes)
  return paceFrom and job>=paceFrom and G.pacedSteps(raw)or raw
 end
 if rowsFrom and job>=rowsFrom and #parks==25 then return rowSteps(origin,parks,job)end
 local a=parks[1];local b=G.formation(origin,job,1)
 local path={{dx=0,dz=0}};local dx,dz=0,0
 local function sign(v)return v<0 and -1 or 1 end
 while dx~=b.x-a.x do dx=dx+sign(b.x-a.x-dx)*math.min(8,math.abs(b.x-a.x-dx));path[#path+1]={dx=dx,dz=dz}end
 while dz~=b.z-a.z do dz=dz+sign(b.z-a.z-dz)*math.min(8,math.abs(b.z-a.z-dz));path[#path+1]={dx=dx,dz=dz}end
 local s={{kind="LOAD"},{kind="UP"}}
 for n=2,#path do s[#s+1]={kind="MOVE",dx=path[n].dx,dz=path[n].dz}end
 s[#s+1]={kind="ALIGN"};s[#s+1]={kind="DOWN"};s[#s+1]={kind="BUILD"};s[#s+1]={kind="UPBACK"};s[#s+1]={kind="ALIGNBACK"}
 for n=#path-1,1,-1 do s[#s+1]={kind="MOVE",dx=path[n].dx,dz=path[n].dz}end
 s[#s+1]={kind="PARK"};return s
end

-- Helper rectangles: relative Xmin,Xmax,Zmin,Zmax,unfiltered count.
G.balanced={
 {{42,47,36,47,301},{36,41,41,47,186},{12,17,0,47,11},{18,23,0,47,151},{24,29,0,47,235},{30,35,0,47,308},{36,41,0,40,202},{42,47,0,35,319}},
 {false,false,false,false,{42,47,35,41,140},{42,47,42,47,139},{42,47,29,34,132},{42,47,0,28,138}},
 {{0,5,0,47,776},{6,11,0,47,740},{12,17,0,47,792},{18,23,0,47,704},{24,29,0,47,745},{30,35,0,47,752},{36,41,0,47,791},{42,47,0,47,715}},
 {{0,5,0,47,467},{6,11,0,47,520},{12,17,0,47,605},{18,23,0,47,655},{24,29,0,47,550},{30,35,0,47,624},{36,41,0,47,499},{42,47,0,47,517}},
 {false,false,{12,17,0,47,32},{18,23,0,47,38},{24,29,0,35,36},false,false,{24,29,36,47,34}},
 {{0,5,0,36,344},{6,11,0,40,182},{12,17,0,47,285},{18,23,0,47,216},{24,29,0,47,96},{0,5,37,42,164},{6,11,41,47,174},{0,5,43,47,186}},
 {{0,5,0,31,43},false,false,false,{0,5,37,41,51},{0,5,42,47,48},{0,5,32,34,28},{0,5,35,36,23}},
 {{0,5,0,33,316},{6,11,0,40,309},{12,17,0,47,247},{18,23,0,47,119},{24,29,0,47,14},{0,5,34,42,177},{6,11,41,47,280},{0,5,43,47,159}},
 {{0,5,0,28,57},false,false,false,false,{0,2,37,47,56},{3,5,37,47,56},{0,5,29,36,50}},
 {{0,5,0,47,74},{6,11,0,47,159},{12,17,0,47,238},{18,23,0,47,328},{24,29,0,47,488},{30,35,0,47,648},{36,41,0,47,655},{42,47,0,47,677}},
 {false,false,false,false,{42,47,31,47,112},{42,47,21,30,61},{36,41,0,47,62},{42,47,0,20,56}},
 {{0,5,0,47,548},{6,11,0,47,616},{12,17,0,47,700},{18,23,0,47,734},{24,29,0,47,807},{30,35,0,47,620},{36,41,0,47,565},{42,47,0,47,571}},
 {{0,5,0,47,345},{6,11,0,47,583},{12,17,0,47,566},{18,23,0,47,647},{24,29,0,47,558},{30,35,0,47,507},{36,41,0,47,559},{42,47,0,47,146}},
 {false,false,{12,17,0,47,239},{18,23,0,47,399},{24,29,0,47,543},{30,35,0,47,124},false,false},
 {false,false,false,{18,20,0,47,46},{24,29,0,47,39},false,{21,23,0,42,21},{21,23,43,47,27}},
 {{0,5,0,47,732},{6,11,0,47,650},{12,17,0,47,611},{18,23,0,47,418},{24,29,0,47,295},{30,35,0,47,213},{36,41,0,47,114},{42,47,0,47,206}},
 {{0,2,0,27,27},{6,11,0,47,51},false,false,false,false,{0,5,28,47,47},{3,5,0,27,24}},
 {{36,41,38,47,317},{42,47,34,47,315},{34,35,0,47,178},{18,23,0,47,34},{24,29,0,47,163},{30,33,0,47,183},{36,41,0,37,333},{42,47,0,33,317}},
 {false,false,false,false,{42,47,36,47,155},{42,47,25,35,78},{36,41,0,47,9},{42,47,0,24,80}},
 {{18,23,26,47,423},{6,11,0,47,751},{12,17,0,47,798},{18,23,0,25,421},{24,29,0,47,833},{30,35,0,47,696},{36,41,0,47,769},{42,47,0,47,769}},
 {{33,35,0,47,368},{6,11,0,47,589},{12,17,0,47,580},{18,23,0,47,568},{24,29,0,47,648},{30,32,0,47,368},{36,41,0,47,586},{42,47,0,47,633}},
 {{12,17,25,47,178},{18,23,24,47,147},{12,17,0,24,178},{18,23,0,23,141},{24,29,0,47,170},{30,35,0,47,81},{36,41,0,47,164},{42,47,0,47,254}},
 {{0,5,0,47,882},{6,11,0,47,754},{12,17,0,47,675},{18,23,0,47,432},{24,29,0,47,432},{30,35,0,47,470},{36,41,0,47,741},{42,47,0,47,799}},
 {{0,5,0,16,327},{6,11,0,47,585},{12,17,0,47,247},{0,5,17,47,327},{36,41,25,47,304},{42,47,17,47,295},{36,41,0,24,307},{42,47,0,16,296}},
 {{0,5,0,47,251},{6,11,0,47,361},false,false,false,false,{36,41,0,47,729},{42,47,0,47,621}},
 {false,false,false,false,{45,47,0,47,281},{36,41,24,47,207},{36,41,0,23,200},{42,44,0,47,284}},
 {{0,5,0,47,839},{6,11,0,47,872},{12,17,0,47,761},{18,23,0,47,715},{24,29,0,47,829},{30,35,0,47,762},{36,41,0,47,867},{42,47,0,47,823}},
 {{0,5,0,47,530},{6,11,0,47,695},{12,17,0,47,844},{18,23,0,47,773},{24,29,0,47,735},{30,35,0,47,719},{36,41,0,47,691},{42,47,0,47,413}},
 {{0,5,0,47,479},{6,11,0,47,572},{12,17,0,47,376},{18,23,0,47,501},{24,29,0,47,375},{30,35,0,47,568},{36,41,0,47,594},{42,47,0,47,572}},
 {{0,5,0,47,461},{6,11,0,47,193},false,false,false,false,{36,41,0,47,250},{42,47,0,47,533}},
 {{0,5,0,47,793},{6,11,0,47,624},{12,17,0,47,432},{18,23,0,47,432},{24,29,0,47,432},{30,35,0,47,681},{36,41,0,47,798},{42,47,0,47,844}},
 {{0,2,0,47,288},{6,11,0,47,553},{30,35,25,47,332},{3,5,0,47,294},{36,41,20,47,289},{30,35,0,24,324},{36,41,0,19,291},{42,47,0,47,568}},
 {{0,2,0,47,285},{6,7,0,47,323},{8,11,0,47,311},{3,5,0,47,281},{36,41,25,47,178},{30,35,0,47,15},{36,41,0,24,178},{42,47,0,47,288}},
 {{0,2,0,8,83},{6,11,0,47,3},{0,2,25,47,158},{3,5,0,11,82},{3,5,25,37,86},{3,5,12,24,86},{3,5,38,47,82},{0,2,9,24,84}},
 {{0,5,0,20,1},{0,5,26,26,1},{0,5,23,23,1},{0,5,29,31,1},{0,5,32,47,2},{0,5,21,22,2},{0,5,24,25,2},{0,5,27,28,2}},
 {{0,5,0,47,833},{6,11,0,47,695},{12,17,0,47,771},{18,23,0,47,769},{24,29,0,25,433},{30,35,0,47,760},{36,41,0,47,666},{24,29,26,47,449}},
 {{0,5,0,47,581},{6,8,0,47,366},{12,17,0,47,584},{18,23,0,47,695},{24,29,0,47,654},{30,35,0,47,590},{36,41,0,47,136},{9,11,0,47,365}},
 {{0,5,0,47,237},{6,11,0,47,87},{12,17,0,47,164},{18,23,0,47,192},{24,29,0,23,126},{30,35,0,24,157},{30,35,25,47,157},{24,29,24,47,125}},
 {{0,5,0,5,170},{6,11,0,8,276},{12,17,0,47,318},{18,23,0,47,241},{24,29,0,47,79},{0,5,14,47,313},{6,11,9,47,309},{0,5,6,13,153}},
 {{0,1,0,10,80},{6,11,0,47,73},false,false,false,false,{0,5,11,47,163},{2,5,0,10,87}},
 {{0,5,0,47,70},{6,11,0,47,63},{12,17,0,47,190},{18,23,0,47,280},{24,29,0,47,408},{30,35,0,47,638},{36,41,0,47,657},{42,47,0,47,668}},
 {{42,47,17,22,48},{42,47,30,32,38},{42,47,9,12,42},{42,47,23,29,45},{42,47,13,16,50},{42,47,33,47,47},{36,41,0,47,60},{42,47,0,8,84}},
 {{0,5,0,47,535},{6,11,0,47,583},{12,17,0,47,704},{18,23,0,47,791},{24,29,0,47,762},{30,35,0,47,623},{36,41,0,47,540},{42,47,0,47,576}},
 {{0,5,0,47,402},{6,11,0,47,562},{12,17,0,47,640},{18,23,0,47,593},{24,29,0,47,515},{30,35,0,47,494},{36,41,0,47,570},{42,47,0,47,214}},
 {{21,23,0,47,274},{6,11,0,47,76},{12,17,0,47,198},{18,20,0,47,248},{24,26,0,47,250},{30,35,0,47,164},{36,41,0,47,37},{27,29,0,47,252}},
 {false,false,false,{18,23,0,47,1},{24,26,0,8,49},false,{27,29,0,47,101},{24,26,9,47,53}},
 {{0,5,0,47,671},{6,11,0,47,641},{12,17,0,47,560},{18,23,0,47,363},{24,29,0,47,247},{30,35,0,47,159},{36,41,0,47,20},{42,47,0,47,259}},
 {{0,5,0,16,56},{6,11,0,47,60},false,false,false,false,{0,5,25,47,112},{0,5,17,24,56}},
 {{36,41,11,47,363},{42,47,15,47,317},{34,35,0,47,200},{18,23,0,47,150},{24,29,0,47,258},{30,33,0,47,230},{36,41,0,10,347},{42,47,0,14,330}},
 {{42,47,11,18,56},{42,47,4,7,53},{42,47,25,47,97},{45,47,0,3,61},{42,47,19,24,52},{42,47,8,10,46},{36,41,0,47,20},{42,44,0,3,55}},
 {{42,47,14,47,317},{39,41,0,47,246},{12,17,0,47,62},{18,23,0,47,206},{24,29,0,47,283},{30,35,0,47,362},{36,38,0,47,236},{42,47,0,13,320}},
 {false,false,false,false,{42,47,14,20,161},{42,47,6,13,144},{42,47,21,47,140},{42,47,0,5,158}},
 {{0,5,0,47,801},{6,11,0,47,760},{12,17,0,47,821},{18,23,0,47,737},{24,29,0,47,789},{30,35,0,47,790},{36,41,0,47,783},{42,47,0,47,766}},
 {{0,5,0,47,464},{6,11,0,47,553},{12,17,0,47,539},{18,23,0,47,589},{24,29,0,47,542},{30,35,0,47,644},{36,41,0,47,558},{42,47,0,47,486}},
 {{0,5,0,47,49},{6,11,0,47,14},{12,17,0,47,121},{18,23,0,13,65},{24,29,0,47,86},{18,23,14,47,60},{36,41,0,47,18},{42,47,0,47,78}},
 {{0,5,0,11,318},{6,11,0,6,222},{12,17,0,47,333},{18,23,0,47,264},{24,29,0,47,176},{30,35,0,47,10},{0,5,12,47,339},{6,11,7,47,230}},
 {{0,5,0,4,32},{0,5,12,13,36},{0,5,17,19,30},{0,1,7,11,38},{0,5,14,16,38},{2,5,7,11,34},{0,5,20,47,35},{0,5,5,6,27}},
}
G.extra={
 [2]={{src=3,worker=1,rect={12,14,32,39},dx=1,dz=0,n=141,rm={[3]=141}},{src=3,worker=2,rect={3,5,32,39},dx=1,dz=0,n=108,rm={[1]=108}},{src=3,worker=3,rect={3,5,16,23},dx=1,dz=0,n=103,rm={[1]=103}},{src=3,worker=4,rect={6,8,24,31},dx=1,dz=0,n=99,rm={[2]=99}},},
 [5]={{src=12,worker=1,rect={0,2,0,7},dx=0,dz=1,n=161,rm={[1]=161}},{src=12,worker=2,rect={3,5,0,7},dx=0,dz=1,n=108,rm={[1]=108}},{src=12,worker=6,rect={9,11,8,15},dx=0,dz=1,n=105,rm={[2]=105}},{src=12,worker=7,rect={12,14,8,15},dx=0,dz=1,n=99,rm={[3]=99}},},
 [7]={{src=10,worker=2,rect={12,14,0,7},dx=0,dz=1,n=112,rm={[3]=112}},{src=10,worker=3,rect={6,8,0,7},dx=0,dz=1,n=70,rm={[2]=70}},{src=10,worker=4,rect={0,2,0,7},dx=0,dz=1,n=34,rm={[1]=34}},},
 [9]={{src=10,worker=2,rect={33,35,16,23},dx=-1,dz=0,n=134,rm={[6]=134}},{src=10,worker=3,rect={39,41,24,31},dx=-1,dz=0,n=121,rm={[7]=121}},{src=10,worker=4,rect={45,47,16,23},dx=-1,dz=0,n=110,rm={[8]=110}},{src=10,worker=5,rect={45,47,32,39},dx=-1,dz=0,n=110,rm={[8]=110}},},
 [11]={{src=31,worker=1,rect={33,35,8,15},dx=0,dz=1,n=109,rm={[6]=109}},{src=31,worker=2,rect={36,38,8,15},dx=0,dz=1,n=72,rm={[7]=72}},{src=31,worker=3,rect={45,47,0,7},dx=0,dz=1,n=72,rm={[8]=72}},{src=31,worker=4,rect={42,44,8,15},dx=0,dz=1,n=71,rm={[8]=71}},},
 [14]={{src=27,worker=1,rect={12,14,8,15},dx=0,dz=1,n=96,rm={[3]=96}},{src=27,worker=2,rect={33,35,8,15},dx=0,dz=1,n=83,rm={[6]=83}},{src=27,worker=7,rect={21,23,0,7},dx=0,dz=1,n=76,rm={[4]=76}},{src=27,worker=8,rect={24,26,0,7},dx=0,dz=1,n=75,rm={[5]=75}},},
 [15]={{src=27,worker=1,rect={24,26,8,15},dx=0,dz=1,n=74,rm={[5]=74}},{src=27,worker=2,rect={21,23,8,15},dx=0,dz=1,n=72,rm={[4]=72}},{src=27,worker=3,rect={27,29,8,15},dx=0,dz=1,n=72,rm={[5]=72}},{src=27,worker=6,rect={18,20,0,7},dx=0,dz=1,n=71,rm={[4]=71}},},
 [17]={{src=18,worker=3,rect={36,38,32,39},dx=-1,dz=0,n=153,rm={[1]=36,[7]=117}},{src=18,worker=4,rect={39,41,40,47},dx=-1,dz=0,n=129,rm={[1]=129}},{src=18,worker=5,rect={42,44,40,47},dx=-1,dz=0,n=96,rm={[2]=96}},{src=18,worker=6,rect={45,47,40,47},dx=-1,dz=0,n=94,rm={[2]=94}},},
 [19]={{src=20,worker=1,rect={33,35,8,15},dx=0,dz=1,n=90,rm={[6]=90}},{src=20,worker=2,rect={36,38,8,15},dx=0,dz=1,n=78,rm={[7]=78}},{src=20,worker=3,rect={36,38,0,7},dx=0,dz=1,n=75,rm={[7]=75}},{src=20,worker=4,rect={39,41,0,7},dx=0,dz=1,n=72,rm={[7]=72}},},
 [25]={{src=27,worker=3,rect={9,11,16,23},dx=1,dz=0,n=104,rm={[2]=104}},{src=27,worker=4,rect={12,14,32,39},dx=1,dz=0,n=96,rm={[3]=96}},{src=27,worker=5,rect={9,11,24,31},dx=1,dz=0,n=94,rm={[2]=94}},{src=27,worker=6,rect={6,8,24,31},dx=1,dz=0,n=84,rm={[2]=84}},},
 [26]={{src=27,worker=1,rect={3,5,24,31},dx=1,dz=0,n=82,rm={[1]=82}},{src=27,worker=2,rect={12,14,40,47},dx=1,dz=0,n=81,rm={[3]=81}},{src=27,worker=3,rect={3,5,16,23},dx=1,dz=0,n=80,rm={[1]=80}},{src=27,worker=4,rect={9,11,32,39},dx=1,dz=0,n=79,rm={[2]=79}},},
 [30]={{src=43,worker=3,rect={42,44,0,7},dx=0,dz=1,n=166,rm={[8]=166}},{src=43,worker=4,rect={3,5,0,7},dx=0,dz=1,n=127,rm={[1]=127}},{src=43,worker=5,rect={0,2,0,7},dx=0,dz=1,n=117,rm={[1]=117}},{src=43,worker=6,rect={39,41,0,7},dx=0,dz=1,n=112,rm={[7]=112}},},
 [40]={{src=41,worker=3,rect={36,38,24,31},dx=-1,dz=0,n=137,rm={[7]=137}},{src=41,worker=4,rect={39,41,16,23},dx=-1,dz=0,n=117,rm={[7]=117}},{src=41,worker=5,rect={33,35,24,31},dx=-1,dz=0,n=110,rm={[6]=110}},{src=41,worker=6,rect={45,47,8,15},dx=-1,dz=0,n=107,rm={[8]=107}},},
 [46]={{src=53,worker=1,rect={27,29,0,7},dx=0,dz=1,n=89,rm={[5]=89}},{src=53,worker=2,rect={21,23,0,7},dx=0,dz=1,n=87,rm={[4]=87}},{src=53,worker=3,rect={18,20,0,7},dx=0,dz=1,n=82,rm={[4]=82}},{src=53,worker=6,rect={24,26,0,7},dx=0,dz=1,n=82,rm={[5]=82}},},
 [48]={{src=49,worker=3,rect={33,35,0,7},dx=-1,dz=0,n=199,rm={[3]=120,[6]=79}},{src=49,worker=4,rect={39,41,16,23},dx=-1,dz=0,n=147,rm={[1]=147}},{src=49,worker=5,rect={36,38,8,15},dx=-1,dz=0,n=146,rm={[1]=104,[7]=42}},{src=49,worker=6,rect={42,44,0,7},dx=-1,dz=0,n=97,rm={[8]=97}},},
 [52]={{src=53,worker=1,rect={12,14,8,15},dx=1,dz=0,n=141,rm={[3]=141}},{src=53,worker=2,rect={3,5,8,15},dx=1,dz=0,n=108,rm={[1]=108}},{src=53,worker=3,rect={3,5,16,23},dx=1,dz=0,n=97,rm={[1]=97}},{src=53,worker=4,rect={6,8,16,23},dx=1,dz=0,n=97,rm={[2]=97}},},
}

G.bySource={}
for job,entries in pairs(G.extra)do
 for _,e in ipairs(entries)do e.dest=job;local t=G.bySource[e.src]or{};G.bySource[e.src]=t;t[#t+1]=e end
end
function G.area(origin,job,i,balanceFrom)
 if not balanceFrom or job<balanceFrom then return G.strip(origin,job,i) end
 local r=G.region(origin,job)
 for _,e in ipairs(G.extra[job]or{})do if e.worker==i then
  local a=e.rect;return r.x+a[1]+48*e.dx,r.x+a[2]+48*e.dx,r.z+a[3]+48*e.dz,r.z+a[4]+48*e.dz
 end end
 local a=G.balanced[job][i]
 if not a then return nil end
 return r.x+a[1],r.x+a[2],r.z+a[3],r.z+a[4]
end
function G.route(job,px,pz,balanceFrom)
 if not balanceFrom or job<balanceFrom then return job,math.floor(px/6)+1 end
 for _,e in ipairs(G.bySource[job]or{})do local a=e.rect
  if e.dest>=balanceFrom and px>=a[1]and px<=a[2]and pz>=a[3]and pz<=a[4]then return e.dest,e.worker end
 end
 for i,a in ipairs(G.balanced[job]) do
  if a and px>=a[1] and px<=a[2] and pz>=a[3] and pz<=a[4] then return job,i end
 end
 error("Unassigned blueprint coordinate")
end
function G.count(job,i,balanceFrom)
 if not balanceFrom or job<balanceFrom then return G.jobs[job].counts[i] end
 local a=G.balanced[job][i];local n=a and a[5]or 0
 for _,e in ipairs(G.extra[job]or{})do if e.worker==i then n=n+e.n end end
 for _,e in ipairs(G.bySource[job]or{})do if e.dest>=balanceFrom then n=n-(e.rm[i]or 0)end end
 return n
end
-- Never route at build height through already built borrowed columns.
-- Return X-first, Z-first or overhead detour; both endpoints must be
-- unborrowed columns for source wave tasks.
function G.routeMode(origin,job,balanceFrom,x,z,tx,tz)
 if not balanceFrom then return 1 end
 local entries=G.bySource[job];if not entries then return 1 end
 local r=G.region(origin,job)
 local function intersects(x0,z0,x1,z1)
  for _,e in ipairs(entries)do if e.dest>=balanceFrom then
   local a=e.rect
   if math.max(x0,x1)>=r.x+a[1]and math.min(x0,x1)<=r.x+a[2]and math.max(z0,z1)>=r.z+a[3]and math.min(z0,z1)<=r.z+a[4]then return true end
  end end
  return false
 end
 if not intersects(x,z,tx,z)and not intersects(tx,z,tx,tz)then return 1 end
 if not intersects(x,z,x,tz)and not intersects(x,tz,tx,tz)then return 2 end
 return 3
end
function G.bounds(origin,job,balanceFrom)
 local r=G.region(origin,job);local x,z=r.x/16,r.z/16
 local x1,z1,x2,z2=x,z,x+2,z+2
 local e=balanceFrom and job>=balanceFrom and G.extra[job]and G.extra[job][1]
 if e then
  if e.dx<0 then x1=x1-1 elseif e.dx>0 then x2=x2+1 end
  if e.dz<0 then z1=z1-1 elseif e.dz>0 then z2=z2+1 end
 end
 assert(x2-x1+1<=5 and z2-z1+1<=5,"Chunk work area exceeds 5x5 cap")
 return x1,z1,x2,z2,(x2-x1+1)*(z2-z1+1)
end

-- Split each original balanced rectangle into two disjoint columns.
G.split16={
 {{1,44},{2,44},false,{2,45},{1,26},{2,41},{1,38},{2,29}},
 {{2,35},{2,35},{2,18},{2,27},{2,37},{2,45},{2,31},{2,25}},
 {{2,31},{2,31},{2,28},{1,20},{1,26},{2,31},{2,30},{2,32}},
 {{2,24},{1,8},{2,21},{2,20},{1,26},{1,32},{2,18},{2,26}},
 {{2,52},{2,52},{2,37},{1,21},{2,32},{2,59},{2,59},{1,26}},
 {{2,32},{1,8},{1,14},{1,20},{2,46},{2,39},{1,8},{2,45}},
 {{2,28},{1,13},{1,7},{2,48},{2,38},{2,44},{2,33},{2,35}},
 {{2,26},{2,36},{1,13},{1,19},{1,24},{1,2},{2,44},{1,1}},
 {{1,1},{2,19},{2,27},{2,18},{2,36},{2,44},{2,44},{1,2}},
 {{2,15},{2,1},{2,4},{2,6},{2,7},{2,9},{2,14},{2,27}},
 {{2,60},{2,59},{2,51},{2,59},{2,36},{1,44},{2,22},{2,16}},
 {{1,3},{2,11},{2,16},{1,20},{2,26},{2,12},{2,10},{2,5}},
 {{2,43},{2,40},{2,35},{2,26},{2,20},{1,32},{2,40},{1,43}},
 {{2,60},{2,59},{1,14},{2,31},{1,26},{2,42},{2,51},{2,51}},
 {{2,58},{2,58},{1,28},{2,43},{1,26},{2,51},{2,40},{2,44}},
 {{2,23},{1,8},{2,9},{2,7},{2,5},{1,32},{1,37},{2,2}},
 {{2,22},{1,7},{2,35},{2,44},{2,44},{1,-3},{2,31},{2,23}},
 {{2,43},{2,36},{1,34},{1,22},{2,46},{2,45},{2,30},{2,25}},
 {{2,61},{2,61},{2,51},{2,51},{2,42},{2,28},{1,37},{2,21}},
 {{2,38},{2,24},{2,26},{2,11},{2,21},{2,21},{2,29},{2,21}},
 {{2,29},{2,24},{2,19},{2,13},{2,29},{2,29},{2,27},{2,27}},
 {{2,33},{1,20},{2,15},{2,14},{2,23},{2,23},{2,24},{1,44}},
 {{2,25},{2,27},{2,23},{1,20},{1,26},{2,24},{2,24},{1,44}},
 {{1,2},{2,18},{2,25},{2,42},{2,34},{2,34},{2,14},{1,44}},
 {{2,23},{2,23},{1,57},{2,35},{2,28},{1,55},{2,24},{2,27}},
 {{2,27},{2,43},{2,19},{2,34},{2,23},{2,30},{2,16},{2,24}},
 {{2,23},{2,14},{2,18},{2,37},{2,36},{2,27},{2,22},{1,44}},
 {{2,21},{2,24},{1,14},{1,20},{1,26},{2,20},{2,23},{2,22}},
 {{2,27},{2,23},{2,23},{2,25},{2,23},{2,27},{2,29},{2,24}},
 {{2,22},{2,25},{2,51},{2,52},{2,50},{2,52},{2,25},{2,21}},
 {{2,25},{2,24},{1,14},{1,20},{1,26},{2,26},{2,28},{2,30}},
 {{2,15},{1,7},{2,31},{2,17},{2,40},{2,17},{2,7},{2,13}},
 {{2,29},{2,25},{2,24},{2,29},{2,33},{2,22},{2,15},{2,23}},
 {{2,4},{2,18},{2,39},{2,8},{2,31},{2,17},{2,40},{2,15}},
 {false,false,false,false,{2,33},{2,21},{2,24},{2,27}},
 {{2,21},{1,8},{2,20},{2,21},{1,26},{2,27},{2,24},{2,37}},
 {{2,27},{2,29},{2,26},{2,24},{2,16},{2,15},{1,36},{2,29}},
 {{2,24},{2,23},{2,24},{2,25},{2,15},{2,17},{2,31},{2,31}},
 {{2,2},{2,4},{1,14},{2,1},{2,0},{2,21},{2,12},{1,2}},
 {{1,0},{1,8},{2,26},{2,20},{2,28},{2,11},{2,21},{1,3}},
 {{2,1},{1,10},{1,14},{1,20},{2,39},{2,39},{2,35},{2,22}},
 {{1,43},{1,45},{2,10},{1,44},{2,14},{2,34},{2,35},{1,45}},
 {{2,43},{2,36},{2,31},{1,20},{2,29},{1,32},{2,38},{2,42}},
 {{2,4},{1,8},{2,15},{2,18},{2,20},{1,32},{2,7},{2,2}},
 {{2,11},{1,8},{1,14},{2,10},{2,12},{1,32},{1,37},{2,11}},
 {{2,52},{2,50},{2,51},false,{2,4},{2,51},{2,8},{2,40}},
 {{2,22},{2,32},{2,38},{2,40},{1,26},{1,32},{1,36},{2,1}},
 {{2,10},{1,8},{2,3},{2,19},{2,12},{2,2},{1,2},{2,20}},
 {{2,15},{2,22},{2,9},{1,21},{1,26},{2,2},{2,3},{2,8}},
 {{2,13},{2,5},{2,27},{1,45},{1,43},{2,8},{1,37},{1,43}},
 {{2,19},{2,6},{1,16},{2,2},{1,26},{2,6},{2,6},{2,6}},
 {{2,11},{2,11},{2,19},{2,19},{2,16},{2,9},{2,23},{2,2}},
 {{2,17},{2,23},{2,20},{1,20},{1,26},{2,18},{1,38},{2,15}},
 {{2,25},{2,24},{2,28},{1,20},{2,26},{2,23},{2,23},{2,22}},
 {{1,4},{2,12},{2,12},{2,10},{2,12},{2,17},{1,36},{2,10}},
 {{2,4},{1,8},{2,6},{2,4},{2,1},false,{2,16},{1,8}},
 {{1,1},{2,12},{1,0},{1,0},{1,1},{1,2},{2,21},{2,5}},
}

function G.area16(origin,job,i,balanceFrom,expandFrom)
 if not expandFrom or job<expandFrom then
  if i>8 then return nil end
  return G.area(origin,job,i,balanceFrom)
 end
 local parent=(i-1)%8+1
 local x0,x1,z0,z1=G.area(origin,job,parent,balanceFrom)
 if not x0 then return nil end
 local cut=G.split16[job][parent]
 if not cut then if i>8 then return nil end;return x0,x1,z0,z1 end
 local region=G.region(origin,job)
 if cut[1]==1 then
  local x=region.x+cut[2]
  if i<=8 then return x0,math.min(x1,x),z0,z1 end
  return math.max(x0,x+1),x1,z0,z1
 end
 local z=region.z+cut[2]
 if i<=8 then return x0,x1,z0,math.min(z1,z)end
 return x0,x1,math.max(z0,z+1),z1
end
function G.owner16(origin,job,parent,x,z,balanceFrom,expandFrom)
 if not expandFrom or job<expandFrom then return parent end
 local cut=G.split16[job][parent]
 if not cut then return parent end
 local r=G.region(origin,job)
 local v=cut[1]==1 and x-r.x or z-r.z
 return v<=cut[2]and parent or parent+8
end

-- Up to 25 disjoint rectangles, indexed by worker and legacy parent.
G.rect25={
 {{1,42,44,36,41},{2,36,41,41,44},{3,12,17,0,47},{4,18,23,0,45},{5,24,26,0,43},{6,30,35,0,39},{7,36,38,0,37},{8,42,47,0,25},{8,42,47,30,32},{6,30,32,42,47},{1,45,47,36,42},{5,27,29,0,42},{7,39,41,0,36},{2,36,41,45,47},{8,42,47,26,29},{8,42,47,33,35},{6,30,35,40,41},{1,45,47,43,47},{4,18,23,46,47},{6,33,35,42,47},{1,42,44,42,47},{5,27,29,43,47},{5,24,26,44,47},{7,39,41,37,40},{7,36,38,38,40}},
 {{1,60,62,32,33},{2,51,53,32,35},{3,51,53,16,18},{4,54,56,24,27},{5,42,43,35,37},{6,42,47,42,43},{7,42,47,29,31},{8,42,47,0,23},{1,60,62,36,37},{5,42,47,38,39},{6,42,47,46,46},{8,42,45,26,28},{7,42,43,32,34},{2,51,53,36,39},{3,51,53,19,23},{4,54,56,28,31},{8,42,47,24,25},{5,44,47,35,37},{6,42,47,47,47},{1,60,62,34,35},{7,44,47,32,34},{1,60,62,38,39},{6,42,47,44,45},{5,42,47,40,41},{8,46,47,26,28}},
 {{1,0,5,0,31},{2,6,11,0,31},{3,12,17,0,28},{4,18,20,0,27},{5,24,26,0,27},{6,30,35,0,20},{7,36,41,0,22},{8,42,47,0,24},{7,36,41,31,39},{6,30,35,32,39},{5,27,29,0,28},{8,42,47,33,47},{4,21,23,0,26},{3,12,17,29,47},{2,6,11,32,47},{1,0,5,32,47},{7,36,41,23,30},{7,36,41,40,47},{6,30,35,21,31},{5,27,29,29,47},{6,30,35,40,47},{5,24,26,28,47},{8,42,47,25,32},{4,21,23,27,47},{4,18,20,28,47}},
 {{1,0,5,0,24},{2,6,8,0,47},{3,12,14,0,21},{4,18,23,0,10},{5,24,26,0,17},{6,30,32,0,21},{7,36,41,0,18},{8,42,47,0,26},{4,18,20,21,47},{6,33,35,0,22},{3,12,17,22,32},{5,27,29,0,19},{2,9,11,0,47},{8,42,47,27,37},{7,36,41,19,47},{1,0,5,25,47},{4,18,23,11,20},{4,21,23,21,47},{6,30,32,22,47},{6,33,35,23,47},{3,12,17,33,47},{3,15,17,0,21},{5,27,29,20,47},{5,24,26,18,47},{8,42,47,38,47}},
 {{1,0,0,48,50},{2,3,5,48,49},{3,12,17,0,47},{4,18,21,0,47},{5,24,29,0,32},{6,9,11,56,57},{7,12,14,56,57},{8,24,29,36,47},{1,0,1,53,53},{2,3,3,53,55},{6,9,10,60,63},{7,12,14,60,61},{1,1,2,48,50},{1,2,2,53,55},{2,3,5,50,52},{6,11,11,60,63},{7,12,14,62,63},{2,4,5,53,55},{6,9,11,58,59},{7,12,14,58,59},{1,1,2,51,52},{1,0,0,51,52},{1,0,1,54,55},{4,22,23,0,47},{5,24,29,33,35}},
 {{1,0,0,0,32},{2,6,8,0,37},{3,12,14,0,41},{4,18,20,0,43},{5,24,29,0,46},{6,0,5,37,39},{7,6,8,41,47},{8,0,5,43,45},{1,0,2,33,34},{3,15,17,0,42},{4,21,23,0,44},{8,0,5,46,46},{1,1,5,0,32},{2,9,11,0,40},{7,9,11,41,47},{6,0,5,40,42},{1,3,5,33,36},{3,12,14,42,47},{3,15,17,43,47},{4,18,20,44,47},{2,6,8,38,40},{8,0,5,47,47},{4,21,23,45,47},{5,24,29,47,47},{1,0,2,35,36}},
 {{1,0,5,0,28},{2,12,12,48,50},{3,6,6,48,55},{4,0,2,48,48},{5,0,5,37,38},{6,0,0,42,44},{7,0,5,32,33},{8,0,5,35,36},{2,14,14,48,51},{2,13,13,48,50},{3,8,8,48,48},{5,0,5,39,39},{6,0,1,45,47},{1,0,0,29,31},{2,14,14,52,55},{3,7,7,48,55},{2,12,12,51,55},{4,0,2,49,55},{2,13,13,51,55},{3,8,8,49,55},{7,0,5,34,34},{5,0,5,40,41},{6,2,5,45,47},{6,1,5,42,44},{1,1,5,29,31}},
 {{1,0,5,0,23},{2,6,6,0,33},{3,12,13,0,45},{4,18,19,0,47},{5,24,29,0,47},{6,0,2,34,38},{7,6,9,41,44},{8,0,1,43,47},{1,0,5,27,29},{2,6,11,37,38},{7,6,8,45,47},{3,14,15,0,47},{6,3,5,34,42},{2,6,11,34,36},{1,0,5,30,33},{8,2,5,43,47},{1,0,5,24,26},{7,9,11,45,47},{2,6,11,39,40},{3,16,17,0,47},{7,10,11,41,44},{4,20,23,0,47},{3,12,13,46,47},{6,0,2,39,42},{2,7,11,0,33}},
 {{1,0,1,0,28},{2,-15,-15,16,19},{3,-9,-9,24,27},{4,-3,-3,16,18},{5,-3,-1,32,34},{6,0,2,37,44},{7,3,5,37,44},{8,0,2,29,36},{2,-15,-14,20,20},{3,-9,-8,28,31},{5,-3,-3,37,39},{4,-3,-2,19,23},{2,-13,-13,20,23},{3,-7,-7,28,31},{4,-1,-1,19,23},{2,-14,-13,16,19},{1,2,5,0,28},{6,0,2,45,47},{7,3,5,45,47},{5,-2,-1,37,39},{3,-8,-7,24,27},{5,-3,-1,35,36},{8,3,5,29,36},{4,-2,-1,16,18},{2,-15,-14,21,23}},
 {{1,0,5,0,47},{2,6,11,0,47},{3,12,17,0,47},{4,18,20,0,6},{5,24,29,0,2},{6,30,32,0,3},{7,36,41,0,10},{8,42,47,0,19},{7,36,41,15,20},{6,30,35,10,14},{5,24,26,8,47},{8,42,47,28,33},{4,18,23,7,8},{7,36,41,11,14},{6,33,35,0,9},{7,36,41,21,47},{5,27,29,8,12},{6,30,35,15,47},{5,24,29,3,7},{8,42,47,20,27},{8,42,47,34,47},{4,21,23,0,6},{4,18,23,9,47},{6,30,32,4,9},{5,27,29,13,47}},
 {{1,33,34,56,60},{2,36,38,56,57},{3,45,47,48,49},{4,42,44,56,57},{5,42,47,31,33},{6,42,44,21,30},{7,36,41,0,22},{8,42,47,0,16},{5,42,47,37,39},{1,33,33,61,63},{3,45,47,52,53},{2,36,38,60,63},{4,42,44,60,61},{7,36,41,23,47},{6,45,47,21,30},{1,35,35,56,60},{5,42,47,40,47},{8,42,47,17,20},{5,42,47,34,36},{1,34,35,61,63},{2,36,38,58,59},{3,45,47,50,51},{4,42,44,62,63},{3,45,47,54,55},{4,42,44,58,59}},
 {{1,0,5,0,47},{2,6,11,0,11},{3,12,17,0,6},{4,18,20,0,23},{5,24,29,0,12},{6,30,32,0,12},{7,36,41,0,5},{8,42,47,0,5},{5,24,29,27,38},{4,21,23,0,24},{6,30,35,13,40},{3,12,15,17,47},{8,42,47,6,44},{7,36,41,11,47},{2,6,11,12,47},{5,24,29,13,26},{5,24,29,39,47},{4,18,20,24,47},{4,21,23,25,47},{6,30,35,41,47},{6,33,35,0,12},{8,42,47,45,47},{3,12,17,7,16},{3,16,17,17,47},{7,36,41,6,10}},
 {{1,0,5,0,43},{2,6,11,0,10},{3,12,17,0,15},{4,18,19,0,26},{5,24,29,0,14},{6,30,32,0,47},{7,36,41,0,9},{8,42,47,0,47},{4,18,23,27,35},{2,6,8,41,47},{3,12,14,36,47},{7,36,38,41,47},{5,24,27,21,47},{6,33,35,0,47},{1,0,5,44,47},{4,20,23,0,26},{4,18,23,36,47},{2,6,11,11,40},{7,39,41,41,47},{5,28,29,21,47},{3,12,17,16,35},{2,9,11,41,47},{3,15,17,36,47},{5,24,29,15,20},{7,36,41,10,40}},
 {{1,12,14,56,60},{2,33,35,56,63},{3,12,14,0,39},{4,18,20,0,31},{5,24,26,0,13},{6,30,35,0,42},{7,21,23,48,55},{8,24,26,48,55},{5,27,29,0,12},{4,18,20,32,47},{5,24,26,38,39},{5,27,29,38,40},{3,15,17,0,38},{4,21,23,32,38},{4,21,23,0,11},{5,24,26,40,47},{5,27,29,41,47},{5,24,26,14,37},{6,30,35,43,47},{3,15,17,39,47},{5,27,29,13,37},{3,12,14,40,47},{4,21,23,39,47},{4,21,23,12,31},{1,12,14,61,63}},
 {{1,24,26,56,57},{2,21,21,56,58},{3,27,27,56,63},{4,18,20,0,43},{5,24,26,0,47},{6,18,20,48,49},{7,21,23,0,42},{8,21,23,43,44},{1,24,24,59,63},{2,21,21,59,63},{3,29,29,56,59},{6,18,20,52,53},{4,18,20,44,47},{3,28,28,56,59},{6,18,20,54,55},{5,27,29,0,47},{1,24,26,58,58},{2,22,22,56,58},{2,22,23,59,63},{1,25,26,59,63},{6,18,20,50,51},{8,21,23,45,47},{3,29,29,60,63},{3,28,28,60,63},{2,23,23,56,58}},
 {{1,0,5,0,15},{2,6,8,0,16},{3,12,14,0,9},{4,18,23,0,3},{5,24,29,0,5},{6,30,32,0,47},{7,36,41,0,47},{8,42,47,0,2},{1,0,5,24,28},{2,9,11,0,13},{3,12,17,10,15},{4,18,23,8,10},{1,0,5,16,18},{1,0,5,32,47},{2,6,8,17,47},{2,9,11,14,47},{3,12,17,16,47},{3,15,17,0,9},{5,24,29,6,47},{4,18,23,11,47},{6,33,35,0,47},{8,42,47,3,47},{4,18,23,4,7},{1,0,5,29,31},{1,0,5,19,23}},
 {{1,0,2,0,27},{2,6,7,0,47},{3,-12,-11,32,34},{4,-9,-7,40,42},{5,-6,-4,40,42},{6,-3,-3,40,43},{7,0,5,28,31},{8,3,5,0,27},{3,-12,-12,36,37},{4,-9,-7,45,45},{5,-6,-4,45,46},{6,-2,-1,40,41},{3,-11,-10,36,39},{3,-10,-10,32,35},{4,-9,-7,47,47},{4,-9,-7,43,44},{2,8,11,0,47},{6,-2,-1,42,47},{5,-6,-4,43,44},{5,-6,-4,47,47},{7,0,5,32,47},{6,-3,-3,44,47},{4,-9,-7,46,46},{3,-12,-11,35,35},{3,-12,-12,38,39}},
 {{1,36,41,38,43},{2,42,47,34,36},{3,34,34,0,42},{4,18,23,0,47},{5,24,29,0,46},{6,30,32,0,45},{7,36,40,0,30},{8,42,47,0,21},{8,42,47,26,29},{7,36,39,31,37},{6,30,31,46,47},{3,35,35,0,40},{8,42,47,22,23},{5,24,26,47,47},{1,36,41,44,47},{8,42,47,30,33},{2,42,47,37,47},{7,40,41,31,37},{7,41,41,0,30},{6,33,33,0,45},{8,42,47,24,25},{6,32,33,46,47},{3,35,35,41,47},{3,34,34,43,47},{5,27,29,47,47}},
 {{1,33,35,56,58},{2,36,38,56,58},{3,36,38,48,51},{4,39,41,48,51},{5,42,47,36,39},{6,42,47,25,28},{7,36,41,0,47},{8,42,47,0,19},{5,42,43,43,47},{1,33,35,62,62},{5,45,47,43,47},{8,42,47,22,24},{2,36,36,62,63},{6,42,44,29,35},{3,36,38,52,53},{5,42,47,40,42},{4,39,41,52,55},{1,33,35,63,63},{5,44,44,43,47},{8,42,47,20,21},{6,45,47,29,35},{3,36,38,54,55},{1,33,35,59,61},{2,36,38,59,61},{2,37,38,62,63}},
 {{1,18,23,26,38},{2,6,11,0,17},{3,12,17,0,15},{4,18,23,0,11},{5,24,29,0,11},{6,30,35,0,21},{7,36,41,0,29},{8,42,47,0,10},{5,24,29,22,30},{3,12,17,27,36},{8,42,47,22,30},{2,6,11,25,31},{6,30,32,22,47},{7,36,41,30,47},{1,18,23,39,47},{4,18,23,12,25},{5,24,29,31,47},{5,24,29,12,21},{3,12,17,16,26},{3,12,17,37,47},{8,42,47,11,21},{8,42,47,31,47},{2,6,11,32,47},{2,6,11,18,24},{6,33,35,22,47}},
 {{1,33,35,0,29},{2,6,11,0,17},{3,12,17,0,7},{4,18,23,0,13},{5,24,29,0,7},{6,30,32,0,29},{7,36,38,0,27},{8,42,47,0,5},{5,24,26,30,47},{8,42,47,28,40},{2,6,11,25,31},{7,36,38,28,47},{3,12,17,20,47},{4,18,23,14,47},{1,33,35,30,47},{6,30,32,30,47},{5,27,29,30,47},{5,24,29,8,29},{8,42,47,6,27},{8,42,47,41,47},{2,6,11,18,24},{7,39,41,0,27},{2,6,11,32,47},{3,12,17,8,19},{7,39,41,28,47}},
 {{1,12,14,25,33},{2,18,20,24,47},{3,12,17,0,11},{4,18,23,0,14},{5,24,29,0,17},{6,30,35,0,47},{7,36,38,0,24},{8,42,44,0,23},{8,45,47,0,24},{3,12,14,16,24},{1,12,17,34,37},{5,24,29,24,29},{7,36,38,25,47},{2,21,23,24,47},{4,18,23,15,23},{8,42,44,24,47},{8,45,47,25,47},{3,12,17,12,15},{1,12,17,38,47},{1,15,17,25,33},{3,15,17,16,24},{5,24,29,18,23},{7,39,41,0,24},{7,39,41,25,47},{5,24,29,30,47}},
 {{1,0,2,0,25},{2,6,11,0,16},{3,12,17,0,23},{4,18,20,0,47},{5,24,26,0,47},{6,30,35,0,24},{7,36,41,0,17},{8,42,44,0,24},{1,0,5,26,37},{8,45,47,0,23},{2,6,11,28,35},{7,36,41,25,32},{3,12,17,24,29},{6,30,35,25,47},{1,0,5,38,47},{1,3,5,0,25},{4,21,23,0,47},{5,27,29,0,47},{8,45,47,24,47},{8,42,44,25,47},{2,6,11,17,27},{7,36,41,33,47},{2,6,11,36,47},{7,36,41,18,24},{3,12,17,30,47}},
 {{1,0,2,0,2},{2,6,11,0,9},{3,12,17,0,25},{4,0,5,17,30},{5,36,41,25,34},{6,42,47,17,34},{7,36,39,0,14},{8,42,44,0,16},{2,6,11,19,31},{1,3,5,0,4},{4,0,5,43,45},{7,36,41,15,24},{5,36,39,35,47},{2,6,11,39,47},{8,45,47,0,16},{6,42,47,35,47},{2,6,11,10,18},{3,12,17,26,47},{4,0,5,31,42},{1,3,5,5,16},{1,0,2,3,16},{4,0,5,46,47},{7,40,41,0,14},{2,6,11,32,38},{5,40,41,35,47}},
 {{1,0,5,0,23},{2,6,11,0,15},{3,57,59,16,23},{4,60,62,32,39},{5,57,59,24,31},{6,54,56,24,31},{7,36,39,0,15},{8,42,44,0,6},{7,36,41,25,29},{8,42,44,28,40},{7,36,41,35,38},{2,6,11,24,31},{7,36,41,16,20},{8,42,47,41,44},{8,45,47,0,27},{1,0,5,24,47},{7,36,41,30,34},{2,6,11,32,47},{7,40,41,0,15},{7,36,41,39,47},{2,6,11,16,23},{7,36,41,21,24},{8,42,47,45,47},{8,45,47,28,40},{8,42,44,7,27}},
 {{1,51,53,24,27},{2,60,62,40,43},{3,51,53,16,19},{4,57,59,32,34},{5,45,47,0,9},{6,36,38,24,30},{7,36,41,0,12},{8,42,44,0,11},{8,42,44,25,31},{5,45,47,24,37},{6,36,39,31,47},{7,36,38,17,23},{8,42,44,38,47},{8,42,44,12,24},{5,45,47,38,47},{5,45,47,10,23},{6,40,41,31,47},{7,36,41,13,16},{6,39,41,24,30},{7,39,41,17,23},{1,51,53,28,31},{2,60,62,44,47},{3,51,53,20,23},{4,57,59,35,39},{8,42,44,32,37}},
 {{1,0,5,0,9},{2,6,11,0,14},{3,12,17,0,18},{4,18,23,0,37},{5,24,29,0,36},{6,30,35,0,11},{7,36,41,0,12},{8,42,44,0,23},{7,36,41,23,30},{8,45,47,0,23},{6,30,35,28,36},{1,0,5,24,37},{5,24,26,37,47},{2,6,11,15,47},{4,18,23,38,47},{3,12,17,19,47},{7,36,41,13,22},{7,36,41,31,47},{8,42,44,24,47},{8,45,47,24,47},{6,30,35,37,47},{1,0,5,38,47},{6,30,35,12,27},{1,0,5,10,23},{5,27,29,37,47}},
 {{1,0,5,0,21},{2,6,11,0,24},{3,12,14,0,22},{4,18,20,0,21},{5,24,26,0,19},{6,30,32,0,20},{7,36,41,0,23},{8,42,47,0,22},{3,15,17,0,22},{4,21,23,0,20},{5,27,29,0,19},{6,30,32,21,47},{2,6,11,25,47},{7,36,41,24,34},{1,0,5,22,47},{3,12,14,23,47},{3,15,17,23,47},{8,42,47,23,47},{4,18,20,22,47},{4,21,23,21,47},{5,27,29,20,47},{5,24,26,20,47},{6,33,35,21,47},{6,33,35,0,20},{7,36,41,35,47}},
 {{1,0,5,0,27},{2,6,11,0,7},{3,12,17,0,23},{4,18,23,0,15},{5,24,29,0,23},{6,30,32,0,27},{7,36,38,0,29},{8,42,47,0,12},{7,36,41,30,40},{2,6,11,24,41},{8,42,44,25,47},{6,30,32,28,47},{4,18,23,26,47},{1,0,5,28,47},{3,12,17,24,47},{5,24,29,24,47},{7,36,41,41,47},{7,39,41,0,29},{8,42,47,13,24},{2,6,11,8,23},{6,33,35,0,27},{2,6,11,42,47},{6,33,35,28,47},{8,45,47,25,47},{4,18,23,16,25}},
 {{1,0,5,0,9},{2,6,11,0,25},{3,42,44,48,51},{4,3,5,48,52},{5,0,2,48,55},{6,39,41,48,55},{7,36,41,0,17},{8,42,47,0,2},{8,42,44,22,36},{1,0,2,23,36},{8,42,47,37,42},{8,42,44,8,21},{7,36,41,26,33},{1,0,5,37,47},{1,0,5,10,22},{2,6,11,26,47},{3,42,44,52,55},{8,45,47,22,36},{8,45,47,8,21},{8,42,47,3,7},{8,42,47,43,47},{4,3,5,53,55},{7,36,41,18,25},{7,36,41,34,47},{1,3,5,23,36}},
 {{1,0,5,0,13},{2,6,11,0,18},{3,12,14,0,47},{4,18,20,0,47},{5,24,26,0,47},{6,30,35,0,26},{7,36,41,0,18},{8,42,47,0,17},{1,0,5,26,37},{7,36,41,29,37},{8,42,44,31,47},{2,6,11,25,30},{6,30,35,27,31},{3,15,17,0,47},{4,21,23,0,47},{5,27,29,0,47},{1,0,5,14,25},{1,0,5,38,47},{7,36,41,19,28},{8,45,47,31,47},{7,36,41,38,47},{8,42,47,18,30},{2,6,11,19,24},{2,6,11,31,47},{6,30,35,32,47}},
 {{1,0,2,0,15},{2,6,7,0,23},{3,30,32,25,31},{4,3,5,0,17},{5,36,41,20,40},{6,30,35,0,13},{7,36,41,0,7},{8,42,47,0,2},{8,42,47,14,37},{2,8,11,0,24},{3,30,35,32,35},{6,30,32,18,24},{4,3,5,18,47},{7,36,41,8,19},{5,36,41,41,47},{1,0,2,16,47},{8,42,43,3,13},{8,42,47,38,47},{2,6,7,24,47},{2,8,11,25,47},{3,33,35,25,31},{6,33,35,18,24},{3,30,35,36,47},{6,30,35,14,17},{8,44,47,3,13}},
 {{1,0,2,0,12},{2,6,7,0,14},{3,8,11,0,20},{4,3,5,0,12},{5,36,41,25,33},{6,30,35,0,47},{7,36,41,0,15},{8,42,47,0,14},{2,6,6,26,47},{3,8,11,25,28},{8,42,44,24,47},{1,0,2,30,41},{4,3,5,30,39},{7,36,41,16,24},{5,36,41,34,47},{2,7,7,26,47},{2,6,7,15,25},{3,8,11,29,47},{3,8,11,21,24},{8,45,47,24,47},{1,0,2,13,29},{4,3,5,13,29},{8,42,47,15,23},{1,0,2,42,47},{4,3,5,40,47}},
 {{1,0,0,0,4},{2,6,11,0,47},{3,0,2,25,32},{4,3,3,0,8},{5,3,5,25,31},{6,3,5,12,14},{7,3,5,38,40},{8,0,2,9,11},{3,0,2,40,42},{5,3,5,32,34},{6,3,5,18,24},{8,0,2,16,19},{1,0,2,5,8},{4,3,5,9,11},{7,3,3,41,47},{3,0,2,45,47},{3,0,2,33,39},{1,1,2,0,4},{6,3,5,15,17},{5,3,5,35,37},{4,4,5,0,8},{7,4,5,41,47},{3,0,2,43,44},{8,0,2,20,24},{8,0,2,12,15}},
 {{1,0,5,0,20},{2,0,5,26,26},{3,0,5,23,23},{4,0,5,29,31},{5,0,5,32,33},{6,0,5,21,21},{7,0,5,24,24},{8,0,5,27,27},{6,0,5,22,22},{7,0,5,25,25},{8,0,5,28,28},{5,0,5,34,47},false,false,false,false,false,false,false,false,false,false,false,false,false},
 {{1,0,5,0,11},{2,6,8,0,17},{3,12,17,0,10},{4,18,23,0,10},{5,24,26,0,25},{6,30,35,0,17},{7,36,41,0,24},{8,24,29,26,37},{1,0,5,22,30},{3,12,14,21,47},{4,18,23,22,30},{6,30,35,28,35},{2,9,11,0,47},{7,36,41,25,47},{8,24,29,38,47},{5,27,29,0,25},{1,0,5,31,47},{1,0,5,12,21},{6,30,35,18,27},{4,18,23,11,21},{3,12,17,11,20},{3,15,17,21,47},{4,18,23,31,47},{6,30,35,36,47},{2,6,8,18,47}},
 {{1,0,5,0,6},{2,6,8,0,29},{3,12,17,0,8},{4,18,23,0,5},{5,24,26,0,16},{6,30,35,0,9},{7,36,41,0,47},{8,9,11,0,29},{4,18,23,25,39},{5,24,29,17,42},{6,30,35,16,38},{3,12,14,27,47},{1,0,2,28,47},{2,6,8,30,47},{8,9,11,30,47},{4,18,23,40,47},{4,18,23,6,24},{5,27,29,0,16},{5,24,29,43,47},{6,30,35,10,15},{3,15,17,27,47},{6,30,35,39,47},{1,3,5,28,47},{3,12,17,9,26},{1,0,5,7,27}},
 {{1,0,5,0,16},{2,6,11,0,23},{3,12,14,0,24},{4,18,23,0,19},{5,24,29,0,15},{6,30,31,0,17},{7,30,32,25,31},{8,24,29,24,31},{1,0,5,25,32},{4,18,23,26,32},{3,12,14,25,47},{7,30,31,32,47},{6,30,35,18,24},{5,24,29,16,23},{8,24,29,32,47},{1,0,5,17,24},{1,0,5,33,47},{4,18,23,33,47},{4,18,23,20,25},{2,6,11,24,47},{3,15,17,0,24},{3,15,17,25,47},{6,32,35,0,17},{7,32,35,32,47},{7,33,35,25,31}},
 {{1,0,5,0,2},{2,6,8,0,4},{3,12,12,0,47},{4,18,21,0,1},{5,24,29,0,47},{6,0,5,14,17},{7,6,11,9,10},{8,0,2,6,13},{3,15,17,0,2},{6,0,1,22,47},{7,6,11,13,15},{2,6,9,5,8},{4,18,19,2,47},{3,13,14,0,47},{1,0,5,3,5},{7,6,11,16,47},{6,0,5,18,21},{8,3,5,6,13},{6,2,5,22,47},{2,9,11,0,4},{7,6,11,11,12},{3,15,17,3,47},{2,10,11,5,8},{4,22,23,0,1},{4,20,23,2,47}},
 {{1,0,0,0,10},{2,6,8,0,47},{3,-12,-11,24,26},{4,-9,-7,16,20},{5,-15,-14,24,28},{6,-3,-1,8,9},{7,0,5,11,16},{8,2,3,0,10},{7,0,5,22,24},{3,-12,-10,27,28},{4,-9,-9,21,23},{5,-15,-15,29,31},{6,-3,-3,12,15},{8,4,5,0,10},{7,0,5,25,47},{1,1,1,0,10},{7,0,5,17,21},{3,-10,-10,24,26},{2,9,11,0,47},{4,-8,-7,21,23},{3,-12,-10,29,31},{5,-14,-13,29,31},{6,-3,-1,10,11},{6,-2,-1,12,15},{5,-13,-13,24,28}},
 {{1,0,5,0,47},{2,6,11,0,47},{3,12,14,0,47},{4,18,20,0,47},{5,24,29,0,36},{6,30,35,0,34},{7,36,41,0,29},{8,42,47,0,15},{8,42,47,23,29},{6,30,32,40,47},{5,24,26,40,47},{7,36,38,36,47},{8,42,47,30,32},{4,21,23,0,41},{8,42,47,16,18},{6,30,35,35,39},{6,33,35,40,47},{7,39,41,36,47},{5,24,29,37,39},{5,27,29,40,47},{7,36,41,30,35},{3,15,17,0,47},{4,21,23,42,47},{8,42,47,33,47},{8,42,47,19,22}},
 {{1,42,43,17,22},{2,42,45,30,32},{3,42,47,9,10},{4,42,44,23,29},{5,42,44,13,14},{6,42,47,33,34},{7,36,38,0,35},{8,42,44,0,8},{8,46,47,0,0},{7,36,37,36,47},{5,42,43,15,16},{1,44,45,17,22},{8,46,47,2,8},{6,42,42,35,47},{4,45,47,23,29},{3,42,47,11,12},{2,46,47,30,32},{8,45,45,0,8},{7,38,41,36,47},{7,39,41,0,35},{5,44,47,15,16},{6,43,47,35,47},{5,45,47,13,14},{1,46,47,17,22},{8,46,47,1,1}},
 {{1,0,5,0,43},{2,6,11,0,6},{3,12,17,0,7},{4,18,20,0,27},{5,24,29,0,10},{6,30,32,0,34},{7,36,41,0,38},{8,42,47,0,42},{4,21,23,0,26},{5,24,26,30,47},{3,12,14,32,47},{6,33,35,0,35},{2,6,11,37,47},{7,36,41,39,47},{8,42,47,43,47},{4,21,23,27,47},{4,18,20,28,47},{5,24,29,11,29},{5,27,29,30,47},{3,12,17,8,31},{3,15,17,32,47},{6,30,32,35,47},{2,6,11,7,36},{6,33,35,36,47},{1,0,5,44,47}},
 {{1,0,5,0,4},{2,6,8,0,8},{3,12,14,0,15},{4,18,23,0,10},{5,24,29,0,12},{6,30,32,0,47},{7,36,41,0,5},{8,42,47,0,47},{3,12,16,16,47},{4,18,23,19,26},{7,36,37,8,47},{2,9,11,0,9},{5,24,29,21,28},{6,33,35,0,47},{1,0,5,5,47},{3,15,17,0,15},{3,17,17,16,47},{7,38,41,8,47},{4,18,23,27,47},{2,9,11,10,47},{4,18,23,11,18},{7,36,41,6,7},{2,6,8,9,47},{5,24,29,29,47},{5,24,29,13,20}},
 {{1,21,23,0,8},{2,6,11,0,47},{3,12,14,0,7},{4,18,20,0,6},{5,24,26,0,9},{6,30,32,0,7},{7,36,41,0,47},{8,27,29,0,9},{1,21,23,12,35},{8,27,29,12,29},{5,24,26,13,32},{4,18,20,11,35},{3,15,17,0,8},{6,33,35,0,47},{1,21,23,9,11},{8,27,29,30,47},{5,24,26,10,12},{4,18,20,36,47},{4,18,20,7,10},{1,21,23,36,47},{5,24,26,33,47},{8,27,29,10,11},{3,15,17,9,47},{3,12,14,8,47},{6,30,32,8,47}},
 {{1,27,27,48,52},{2,21,21,48,50},{3,18,20,48,50},{4,18,23,0,47},{5,24,26,0,4},{6,24,26,48,50},{7,27,29,0,4},{8,24,26,9,40},{7,27,29,9,41},{1,27,28,53,55},{2,21,23,51,51},{3,18,20,52,52},{6,24,25,52,55},{7,27,29,5,8},{8,24,26,41,47},{6,24,26,51,51},{2,21,23,52,55},{1,28,29,48,52},{5,24,26,5,8},{7,27,29,42,47},{3,18,20,51,51},{1,29,29,53,55},{3,18,20,53,55},{2,22,23,48,50},{6,26,26,52,55}},
 {{1,0,1,0,22},{2,6,11,0,26},{3,12,17,0,33},{4,18,20,0,40},{5,24,26,0,47},{6,30,35,0,47},{7,36,41,0,47},{8,42,47,0,1},{1,0,2,23,31},{2,6,11,33,39},{3,12,17,39,44},{4,18,20,41,47},{1,0,5,32,34},{2,6,9,27,32},{1,2,5,0,22},{2,6,11,40,47},{3,12,17,34,38},{3,12,17,45,47},{8,42,47,2,47},{5,27,29,0,47},{4,21,23,0,40},{2,10,11,27,32},{4,21,23,41,47},{1,3,5,23,31},{1,0,5,35,47}},
 {{1,0,5,0,10},{2,6,8,0,47},{3,-15,-13,0,2},{4,-9,-9,16,19},{5,-12,-12,8,12},{6,-6,-4,0,2},{7,0,2,25,47},{8,0,5,17,20},{3,-15,-13,4,4},{4,-9,-8,20,23},{5,-12,-10,13,13},{7,3,5,25,34},{3,-15,-13,6,7},{6,-6,-4,3,4},{3,-15,-13,3,3},{5,-11,-10,8,12},{4,-7,-7,20,23},{4,-8,-7,16,19},{5,-12,-10,14,15},{3,-15,-13,5,5},{7,3,5,35,47},{2,9,11,0,47},{1,0,5,11,16},{8,0,5,21,24},{6,-6,-4,5,7}},
 {{1,36,41,11,15},{2,42,47,15,18},{3,34,35,0,47},{4,18,21,0,47},{5,24,26,0,1},{6,30,33,0,2},{7,36,38,0,3},{8,42,45,0,8},{2,42,47,23,26},{7,36,41,4,5},{5,27,29,0,2},{8,42,47,9,11},{2,42,47,27,47},{7,36,39,6,10},{7,39,41,0,3},{6,30,33,3,3},{2,42,47,19,22},{4,22,23,0,47},{5,27,29,3,47},{5,24,26,2,47},{8,42,47,12,14},{1,36,41,16,47},{8,46,47,0,8},{6,30,33,4,47},{7,40,41,6,10}},
 {{1,42,47,11,13},{2,42,47,4,4},{3,42,43,25,27},{4,45,45,0,3},{5,42,43,19,22},{6,42,47,8,8},{7,36,41,0,47},{8,42,42,0,3},{3,42,47,28,29},{4,46,46,0,3},{1,42,44,14,18},{8,44,44,0,3},{2,42,47,6,6},{3,42,46,30,47},{5,44,47,19,24},{6,42,47,9,9},{3,44,47,25,27},{4,47,47,0,3},{1,45,47,14,18},{3,47,47,30,47},{8,43,43,0,3},{6,42,47,10,10},{5,42,43,23,24},{2,42,47,5,5},{2,42,47,7,7}},
 {{1,42,47,14,16},{2,39,41,0,6},{3,12,17,0,47},{4,18,23,0,2},{5,24,26,0,4},{6,30,32,0,6},{7,36,38,0,6},{8,42,47,0,3},{6,30,35,7,9},{8,42,44,7,13},{1,42,47,20,23},{5,27,29,0,5},{2,39,41,7,11},{7,36,38,7,11},{4,18,23,3,47},{6,30,35,10,47},{6,33,35,0,6},{8,45,47,7,13},{1,42,47,17,19},{1,42,47,24,47},{8,42,47,4,6},{5,27,29,6,47},{5,24,26,5,47},{2,39,41,12,47},{7,36,38,12,47}},
 {{1,60,62,8,9},{2,51,53,8,11},{3,51,53,16,19},{4,54,56,16,19},{5,42,43,14,16},{6,42,47,6,7},{7,42,47,21,23},{8,42,47,0,1},{5,42,44,17,20},{8,42,47,3,3},{6,42,47,10,11},{1,60,62,12,13},{7,42,47,24,25},{2,51,53,12,15},{3,51,53,20,23},{4,54,56,20,23},{5,45,47,17,20},{8,42,47,2,2},{6,42,47,12,13},{8,42,47,4,5},{7,42,47,26,47},{5,44,47,14,16},{1,60,62,10,11},{1,60,62,14,15},{6,42,47,8,9}},
 {{1,0,5,0,17},{2,6,11,0,23},{3,12,17,0,10},{4,18,20,0,47},{5,24,26,0,47},{6,30,35,0,10},{7,36,38,0,21},{8,42,44,0,15},{6,30,35,19,30},{7,39,41,0,18},{8,42,47,16,23},{3,12,17,21,31},{2,6,11,24,30},{5,27,29,0,47},{1,0,5,18,47},{4,21,23,0,47},{7,39,41,19,47},{6,30,35,11,18},{6,30,35,31,47},{8,42,47,24,47},{7,36,38,22,47},{8,45,47,0,15},{3,12,17,32,47},{2,6,11,31,47},{3,12,17,11,20}},
 {{1,0,5,0,25},{2,6,11,0,9},{3,12,17,0,28},{4,18,20,0,29},{5,24,29,0,13},{6,30,35,0,11},{7,36,41,0,9},{8,42,47,0,22},{6,30,32,24,47},{4,21,23,0,31},{7,36,38,24,47},{2,6,11,25,34},{5,24,29,27,47},{3,12,17,29,47},{8,42,47,23,47},{1,0,5,26,47},{6,30,35,12,23},{6,33,35,24,47},{4,21,23,32,47},{4,18,20,30,47},{7,39,41,24,47},{2,6,11,10,24},{2,6,11,35,47},{7,36,41,10,23},{5,24,29,14,26}},
 {{1,0,4,0,47},{2,6,11,0,47},{3,12,17,0,6},{4,18,20,0,10},{5,24,29,0,9},{6,18,23,14,17},{7,36,41,0,47},{8,42,47,0,6},{3,12,17,13,16},{5,24,29,13,15},{8,42,42,11,47},{4,18,21,11,13},{3,12,15,17,47},{6,18,23,18,20},{3,12,17,9,12},{1,5,5,0,47},{5,24,29,16,47},{5,24,29,10,12},{8,42,47,7,10},{8,43,47,11,47},{3,16,17,17,47},{4,21,23,0,10},{6,18,23,21,47},{4,22,23,11,13},{3,12,17,7,8}},
 {{1,0,1,0,4},{2,6,8,0,1},{3,12,14,0,6},{4,18,20,0,4},{5,24,29,0,1},{6,30,35,0,47},{7,0,2,12,16},{8,6,8,7,11},{7,0,0,17,47},{3,12,17,7,8},{1,0,5,5,8},{4,18,19,5,47},{8,9,11,7,47},{2,9,11,0,6},{5,24,29,2,47},{3,15,17,0,6},{7,1,5,17,47},{7,3,5,12,16},{1,2,5,0,4},{3,12,17,9,47},{1,0,5,9,11},{4,21,23,0,4},{4,20,23,5,47},{2,6,8,2,6},{8,6,8,12,47}},
 {{1,0,0,0,4},{2,0,1,12,12},{3,0,0,17,19},{4,0,0,7,8},{5,0,0,14,16},{6,2,2,7,11},{7,0,0,20,21},{8,0,5,5,5},{4,1,1,7,9},{5,2,5,14,16},{2,0,1,13,13},{7,0,5,22,23},{6,3,3,7,11},{1,2,5,0,4},{3,1,5,17,19},{8,0,5,6,6},{5,1,1,14,16},{4,1,1,10,11},{6,4,5,7,11},{1,1,1,0,4},{7,0,5,24,47},{2,2,5,12,12},{2,2,5,13,13},{7,1,5,20,21},{4,0,0,9,11}},
}

local rectParents={}
for j,items in ipairs(G.rect25)do
 local by={};for i,a in ipairs(items)do if a then local list=by[a[1]]or{};list[#list+1]=i;by[a[1]]=list end end
 rectParents[j]=by
end
function G.areaFor(origin,job,i,balanceFrom,expandFrom,fleetSize)
 if fleetSize~=25 or not expandFrom or job<expandFrom then return G.area16(origin,job,i,balanceFrom,expandFrom)end
 local a=G.rect25[job][i];if not a then return nil end
 local r=G.region(origin,job);return r.x+a[2],r.x+a[3],r.z+a[4],r.z+a[5]
end
function G.ownerFor(origin,job,parent,x,z,balanceFrom,expandFrom,fleetSize)
 if fleetSize~=25 or not expandFrom or job<expandFrom then return G.owner16(origin,job,parent,x,z,balanceFrom,expandFrom)end
 local j=G.jobs[job];local px,pz=x-(origin.x-origin.x%16+j.rx*48),z-(origin.z-origin.z%16+j.rz*48)
 for _,i in ipairs(rectParents[job][parent]or{})do local a=G.rect25[job][i]
  if px>=a[2]and px<=a[3]and pz>=a[4]and pz<=a[5]then return i end
 end
 error("Unassigned coordinate in 25-worker plan")
end

G.rect64={
 {{1,42,44,36,38},{2,36,38,41,42},{3,12,17,0,47},{4,18,21,0,45},{5,24,25,0,43},{6,30,32,0,39},{7,36,37,0,37},{8,42,46,0,23},{8,42,44,30,32},{6,30,32,42,44},{1,45,47,36,37},{5,27,27,0,42},{7,39,40,0,36},{2,36,38,45,46},{8,42,45,26,27},{8,42,43,33,35},{6,30,31,40,41},{1,45,47,43,45},{4,18,23,46,46},{6,33,35,42,44},{1,42,44,42,44},{5,27,29,43,44},{5,24,26,44,44},{7,39,41,37,38},{7,36,38,38,38},{2,39,41,41,42},{2,36,39,47,47},{8,42,47,28,28},{6,34,34,0,39},{8,45,47,33,35},{4,18,19,47,47},{1,45,47,40,42},{6,30,32,45,47},{8,45,47,30,32},{8,42,47,24,25},{6,32,35,40,41},{1,42,44,39,41},{6,33,35,45,47},{1,42,43,45,47},{1,45,47,46,47},{4,23,23,0,45},{5,29,29,0,42},{5,27,29,45,47},{5,24,26,45,47},{7,39,41,39,40},{5,26,26,0,43},{7,38,38,0,37},{7,41,41,0,36},{8,44,44,33,35},{2,39,41,45,46},{7,36,38,39,40},{2,36,38,43,44},{2,39,41,43,44},{8,42,47,29,29},{1,45,47,38,39},{6,35,35,0,39},{4,20,23,47,47},{2,40,41,47,47},{1,44,44,45,47},{4,22,22,0,45},{5,28,28,0,42},{6,33,33,0,39},{8,46,47,26,27},{8,47,47,0,23}},
 {{1,60,62,32,32},{2,51,53,32,32},{3,51,51,16,18},{4,54,56,24,24},{5,42,42,35,37},{6,42,47,42,42},{7,42,44,29,30},{8,42,46,0,23},{1,60,62,36,36},{5,42,47,38,38},{6,42,44,46,46},{8,42,45,26,27},{7,42,43,32,32},{2,51,53,36,36},{3,51,53,19,19},{4,54,56,28,28},{8,42,47,24,24},{5,44,44,35,37},{6,42,44,47,47},{1,60,62,34,34},{7,44,44,32,33},{1,60,62,38,38},{6,42,47,44,44},{5,42,47,40,40},{8,46,47,26,26},{7,45,47,29,29},{3,51,51,21,23},{2,51,53,34,34},{2,51,53,38,38},{4,54,56,30,30},{4,54,56,26,26},{7,45,47,32,34},{3,52,52,16,18},{5,45,47,35,37},{1,60,62,33,33},{8,47,47,0,23},{1,60,62,37,37},{6,45,47,46,46},{8,42,47,25,25},{6,42,47,45,45},{7,45,47,30,31},{6,45,47,47,47},{5,42,47,39,39},{8,42,45,28,28},{5,42,47,41,41},{5,43,43,35,37},{3,52,53,21,23},{6,42,47,43,43},{1,60,62,35,35},{1,60,62,39,39},{3,53,53,16,18},{8,46,47,27,28},{2,51,53,35,35},{2,51,53,39,39},{4,54,56,29,29},{2,51,53,37,37},{4,54,56,27,27},{2,51,53,33,33},{3,51,53,20,20},{7,42,44,31,31},{7,44,44,34,34},{7,42,43,33,34},{4,54,56,31,31},{4,54,56,25,25}},
 {{1,0,5,0,21},{2,6,11,0,15},{3,12,17,0,13},{4,18,20,0,17},{5,24,26,0,18},{6,30,32,0,20},{7,36,38,0,22},{8,42,47,0,21},{7,36,41,31,34},{6,30,35,32,35},{5,27,29,0,18},{8,42,44,33,40},{4,21,23,0,17},{3,12,17,29,31},{2,6,8,32,40},{1,0,5,32,37},{7,36,38,23,30},{7,36,41,40,43},{6,30,35,21,25},{5,27,29,29,41},{6,30,31,40,47},{5,24,26,28,41},{8,42,47,25,28},{4,21,23,27,38},{4,18,20,28,39},{8,45,47,33,40},{3,12,14,19,28},{2,6,11,41,44},{3,12,17,41,43},{2,6,9,21,31},{1,0,2,26,31},{1,0,2,42,47},{7,36,41,35,39},{7,39,41,0,22},{5,27,29,42,47},{7,39,41,23,30},{8,42,47,29,32},{7,36,41,44,47},{6,33,35,0,20},{6,30,35,36,39},{6,30,35,26,31},{4,21,23,39,47},{5,24,26,19,27},{5,27,29,19,28},{6,32,35,40,47},{5,24,26,42,47},{4,18,20,18,27},{8,45,47,41,47},{8,42,47,22,24},{2,9,11,32,40},{4,18,20,40,47},{8,42,44,41,47},{3,12,17,14,18},{4,21,23,18,26},{3,12,17,44,47},{2,6,11,16,20},{3,15,17,19,28},{3,12,17,32,40},{2,6,11,45,47},{2,10,11,21,31},{1,3,5,26,31},{1,3,5,42,47},{1,0,5,22,25},{1,0,5,38,41}},
 {{1,0,2,0,20},{2,6,8,0,14},{3,12,14,0,12},{4,18,20,0,10},{5,24,26,0,10},{6,30,32,0,12},{7,36,38,0,13},{8,42,44,0,19},{4,18,20,21,34},{6,33,35,0,13},{3,12,14,22,32},{5,27,29,0,11},{2,9,11,0,13},{8,42,47,27,31},{7,36,41,19,24},{1,0,5,25,29},{4,18,20,11,20},{4,21,23,21,34},{6,30,32,22,33},{6,33,35,23,33},{3,12,17,33,40},{3,15,17,0,12},{5,27,29,20,29},{5,24,26,18,27},{8,42,47,38,43},{2,6,8,19,31},{2,9,11,19,31},{7,36,41,32,39},{8,45,47,0,23},{7,39,39,0,18},{1,3,5,0,17},{1,0,5,36,41},{4,21,23,11,20},{4,21,23,35,47},{4,18,20,35,47},{4,21,23,0,10},{6,30,32,13,21},{3,12,17,41,47},{6,30,32,34,47},{6,33,35,34,47},{6,33,35,14,22},{3,12,14,13,21},{3,15,17,13,21},{3,15,17,22,32},{5,27,29,30,47},{5,24,26,28,47},{7,36,38,14,18},{5,27,29,12,19},{8,42,47,32,37},{5,24,26,11,17},{2,6,8,15,18},{8,42,47,44,47},{2,9,11,14,18},{2,6,8,32,47},{7,36,41,40,47},{8,42,44,20,26},{2,9,11,32,47},{7,36,41,25,31},{8,45,47,24,26},{1,0,5,42,47},{1,3,5,18,24},{1,0,2,21,24},{1,0,5,30,35},{7,40,41,0,18}},
 {{1,0,0,48,49},{2,3,5,48,48},{3,12,17,0,34},{4,18,21,0,31},{5,24,25,0,32},{6,9,11,56,56},{7,12,14,56,56},{8,24,24,36,47},{1,0,0,53,53},{2,3,3,53,53},{6,9,9,60,60},{7,12,14,60,60},{1,1,1,48,50},{1,2,2,53,53},{2,3,3,50,52},{6,11,11,60,61},{7,12,12,62,63},{2,4,4,53,55},{6,9,9,58,59},{7,12,14,58,58},{1,1,1,51,51},{1,0,0,51,51},{1,0,0,54,54},{4,22,22,0,47},{5,24,26,33,35},{6,10,10,60,60},{8,27,29,36,38},{1,2,2,54,54},{2,4,4,50,52},{3,12,16,38,47},{2,3,3,55,55},{7,14,14,62,63},{6,10,10,58,59},{7,12,12,61,61},{2,5,5,53,55},{2,3,5,49,49},{1,2,2,51,52},{1,1,1,53,53},{1,0,0,52,52},{1,2,2,55,55},{6,9,11,57,57},{7,12,14,57,57},{7,12,14,59,59},{1,2,2,48,50},{2,5,5,50,52},{6,11,11,62,63},{4,23,23,0,47},{5,27,29,33,35},{1,0,0,50,50},{4,18,21,32,47},{8,25,26,36,47},{6,10,10,61,63},{5,26,29,0,32},{3,12,17,35,37},{6,9,9,61,63},{7,13,13,62,63},{8,27,29,39,47},{1,1,1,52,52},{1,0,1,55,55},{6,11,11,58,59},{3,17,17,38,47},{7,13,14,61,61},{2,3,3,54,54},{1,1,1,54,54}},
 {{1,0,0,0,25},{2,6,8,0,36},{3,12,12,0,39},{4,18,18,0,43},{5,24,24,0,46},{6,0,1,37,39},{7,6,8,41,42},{8,0,1,43,45},{1,0,2,33,33},{3,15,15,0,42},{4,21,21,0,44},{8,0,1,46,46},{1,1,5,0,28},{2,9,9,0,38},{7,9,11,41,43},{6,0,2,40,41},{1,3,5,33,35},{3,12,14,42,44},{3,15,17,43,44},{4,18,20,44,45},{2,6,7,38,40},{8,0,2,47,47},{4,21,23,45,45},{5,24,26,47,47},{1,0,1,35,36},{1,1,1,31,32},{1,0,0,28,29},{7,6,6,45,47},{8,2,3,43,45},{7,9,11,44,45},{6,3,5,40,42},{6,3,5,37,39},{2,9,11,39,40},{3,12,14,45,47},{3,12,14,40,41},{3,16,16,0,42},{1,3,5,36,36},{4,19,19,0,43},{2,6,8,37,37},{3,15,17,45,47},{8,3,5,47,47},{1,0,2,34,34},{4,18,20,46,47},{1,1,5,29,30},{2,10,11,0,38},{4,22,23,0,44},{5,25,29,0,46},{8,4,5,43,45},{7,6,8,43,44},{4,21,23,46,47},{7,9,11,46,47},{1,0,0,26,27},{6,0,2,42,42},{5,27,29,47,47},{3,17,17,0,42},{6,2,2,37,39},{8,2,5,46,46},{1,0,0,30,32},{1,2,5,31,32},{7,7,8,45,47},{2,8,8,38,40},{1,2,2,35,36},{3,13,14,0,39},{4,20,20,0,43}},
 {{1,0,5,0,24},{2,12,12,48,48},{3,6,6,48,48},{4,0,0,48,48},{5,0,1,37,37},{6,0,0,42,42},{7,0,0,32,32},{8,0,0,35,35},{2,14,14,48,48},{2,13,13,48,48},{3,8,8,48,48},{5,0,0,39,39},{6,0,0,45,45},{1,0,0,29,29},{2,14,14,52,52},{3,7,7,48,48},{2,12,12,51,51},{4,0,2,49,50},{2,13,13,51,51},{3,8,8,49,49},{7,0,0,34,34},{5,0,0,40,40},{6,2,2,45,47},{6,1,1,42,44},{1,1,1,29,31},{8,0,1,36,36},{5,0,0,38,38},{2,14,14,51,51},{1,0,0,27,28},{3,6,6,49,55},{3,7,7,49,55},{3,8,8,50,55},{2,12,12,52,55},{2,13,13,52,55},{2,14,14,53,55},{7,0,0,33,33},{5,0,0,41,41},{2,12,12,50,50},{4,0,2,51,55},{4,1,2,48,48},{6,1,1,45,47},{5,2,5,37,37},{8,2,5,36,36},{1,0,0,30,30},{6,0,0,43,43},{2,14,14,49,50},{2,13,13,49,50},{1,1,5,27,28},{6,2,5,42,44},{1,2,5,29,31},{6,3,5,45,47},{1,0,5,25,26},{8,1,5,35,35},{5,1,5,39,39},{7,1,5,34,34},{5,1,5,38,38},{1,0,0,31,31},{6,0,0,44,44},{7,1,5,32,32},{5,1,5,40,40},{7,1,5,33,33},{5,1,5,41,41},{6,0,0,46,47},{2,12,12,49,49}},
 {{1,0,0,0,23},{2,6,6,0,30},{3,12,13,0,44},{4,18,18,0,47},{5,24,29,0,47},{6,0,2,34,35},{7,6,7,41,44},{8,0,0,43,45},{1,0,1,27,29},{2,6,11,37,37},{7,6,6,45,47},{3,14,14,0,47},{6,3,5,34,37},{2,6,7,34,36},{1,0,2,30,31},{8,2,2,43,47},{1,0,2,24,26},{7,9,9,45,47},{2,6,7,39,40},{3,16,16,0,47},{7,10,11,41,42},{4,20,20,0,47},{3,12,12,46,47},{6,0,0,39,42},{2,7,11,0,32},{1,4,4,27,29},{6,3,5,38,39},{8,1,1,43,45},{2,8,8,34,36},{8,4,4,43,47},{2,10,10,39,40},{1,0,5,32,33},{1,1,1,0,23},{1,3,3,24,26},{3,15,15,0,47},{7,11,11,45,47},{7,8,8,45,47},{7,8,9,41,44},{7,10,11,43,44},{2,6,11,38,38},{3,17,17,0,47},{4,19,19,0,47},{3,12,13,45,45},{4,21,23,0,47},{2,9,11,34,36},{7,10,10,45,47},{6,0,2,36,38},{7,7,7,45,47},{3,13,13,46,47},{6,1,2,39,42},{2,6,6,31,33},{6,3,5,40,42},{1,5,5,27,29},{2,7,11,33,33},{8,0,0,46,47},{1,2,3,27,29},{1,3,5,30,31},{8,3,3,43,47},{2,11,11,39,40},{1,2,5,0,23},{1,4,5,24,26},{8,1,1,46,47},{8,5,5,43,47},{2,8,9,39,40}},
 {{1,0,1,0,22},{2,-15,-15,16,17},{3,-9,-9,24,26},{4,-3,-3,16,16},{5,-3,-3,32,34},{6,0,2,37,41},{7,3,5,37,40},{8,0,2,29,32},{2,-15,-15,20,20},{3,-9,-9,28,28},{5,-3,-3,37,37},{4,-3,-3,19,20},{2,-13,-13,20,21},{3,-7,-7,28,29},{4,-1,-1,19,19},{2,-14,-14,16,17},{1,2,5,0,25},{6,0,2,45,46},{7,3,5,45,46},{5,-2,-1,37,37},{3,-8,-8,24,26},{5,-3,-1,35,35},{8,3,5,29,32},{4,-2,-2,16,17},{2,-15,-14,21,21},{3,-9,-8,29,29},{4,-3,-3,21,23},{2,-13,-13,22,22},{5,-2,-1,39,39},{2,-13,-13,16,19},{1,2,3,26,28},{7,3,5,47,47},{3,-7,-7,24,27},{3,-7,-7,30,30},{6,0,2,42,44},{2,-15,-15,19,19},{5,-3,-1,36,36},{6,0,2,47,47},{5,-2,-2,32,34},{4,-1,-1,20,20},{8,3,5,33,36},{1,0,1,23,28},{7,3,5,41,44},{3,-9,-9,27,27},{8,0,2,33,36},{4,-1,-1,16,18},{4,-3,-3,17,18},{5,-3,-3,38,39},{2,-14,-14,20,20},{2,-15,-14,22,23},{2,-13,-13,23,23},{5,-2,-1,38,38},{3,-8,-8,28,28},{4,-2,-2,21,23},{5,-1,-1,32,34},{4,-1,-1,21,23},{3,-8,-8,27,27},{3,-9,-8,30,31},{3,-7,-7,31,31},{1,4,5,26,28},{2,-15,-15,18,18},{4,-2,-2,19,20},{2,-14,-14,18,19},{4,-2,-2,18,18}},
 {{1,0,5,0,47},{2,6,11,0,1},{3,12,17,0,2},{4,18,20,0,3},{5,24,27,0,2},{6,30,30,0,3},{7,36,36,0,10},{8,42,47,0,14},{7,36,38,15,17},{6,30,32,10,14},{5,24,24,8,11},{8,42,47,28,30},{4,18,23,7,7},{7,36,37,11,14},{6,33,35,0,5},{7,36,37,21,23},{5,27,29,8,12},{6,30,35,15,16},{5,24,26,3,4},{8,42,47,20,24},{8,42,45,34,47},{4,21,23,0,3},{4,18,22,9,47},{6,30,32,4,6},{5,27,28,13,47},{7,36,37,24,47},{7,38,38,0,10},{7,40,40,11,14},{6,33,35,10,12},{7,39,41,15,17},{3,12,17,5,47},{6,33,34,6,9},{5,27,29,3,7},{8,42,47,31,31},{6,30,31,17,47},{5,24,26,12,47},{8,42,43,15,19},{8,42,47,25,27},{5,28,29,0,2},{8,46,47,34,47},{4,18,20,4,6},{2,6,11,2,47},{4,21,23,4,6},{4,18,23,8,8},{6,30,32,7,9},{5,29,29,13,47},{7,37,37,0,10},{7,38,41,21,23},{4,23,23,9,47},{7,38,39,11,14},{8,44,47,15,19},{6,33,35,13,14},{3,12,17,3,4},{5,25,26,8,11},{6,35,35,6,9},{7,38,41,24,47},{7,39,41,0,10},{7,36,38,18,20},{5,24,26,5,7},{6,31,32,0,3},{7,39,41,18,20},{8,42,47,32,33},{6,32,35,17,47},{7,41,41,11,14}},
 {{1,33,34,56,58},{2,36,38,56,56},{3,45,47,48,48},{4,42,44,56,56},{5,42,43,31,33},{6,42,44,21,25},{7,36,38,0,22},{8,42,47,0,14},{5,42,45,37,39},{1,33,33,61,61},{3,45,47,52,52},{2,36,38,60,60},{4,42,44,60,60},{7,36,39,23,24},{6,45,47,21,25},{1,35,35,56,58},{5,42,46,40,42},{8,42,47,17,17},{5,42,43,34,36},{1,34,34,61,61},{2,36,38,58,58},{3,45,47,50,50},{4,42,44,62,62},{3,45,47,54,54},{4,42,44,58,58},{7,40,40,23,47},{2,36,38,62,62},{1,35,35,61,63},{8,42,45,19,20},{6,42,44,26,28},{5,42,46,43,47},{1,33,34,59,59},{6,45,47,26,30},{7,39,41,0,19},{5,45,47,34,36},{1,35,35,59,59},{5,44,47,31,33},{5,46,47,37,39},{8,42,47,15,16},{3,45,47,49,49},{2,36,38,57,57},{4,42,44,63,63},{1,34,34,62,63},{2,36,38,59,59},{4,42,44,57,57},{1,33,34,60,60},{1,33,33,62,63},{7,41,41,23,47},{3,45,47,51,51},{3,45,47,53,53},{3,45,47,55,55},{2,36,38,63,63},{4,42,44,61,61},{7,36,39,25,47},{4,42,44,59,59},{2,36,38,61,61},{5,47,47,43,47},{8,42,47,18,18},{6,42,44,29,30},{8,46,47,19,20},{1,35,35,60,60},{5,44,44,34,36},{5,47,47,40,42},{7,39,41,20,22}},
 {{1,0,3,0,45},{2,6,8,0,4},{3,12,17,0,3},{4,18,20,0,10},{5,24,26,0,6},{6,30,32,0,6},{7,36,38,0,5},{8,42,45,0,2},{5,24,29,27,32},{4,21,23,0,11},{6,30,35,13,15},{3,12,13,17,47},{8,42,42,6,44},{7,36,41,11,15},{2,6,8,12,42},{5,24,29,13,19},{5,24,26,39,42},{4,18,20,24,38},{4,21,23,25,38},{6,30,32,41,47},{6,33,35,0,5},{8,42,43,45,47},{3,12,17,7,11},{3,16,17,17,38},{7,36,41,6,8},{7,36,41,43,44},{1,4,5,0,42},{8,42,44,3,5},{2,6,11,5,7},{2,9,11,12,42},{5,27,29,39,42},{5,24,29,7,9},{5,24,29,20,26},{4,21,23,12,24},{5,24,29,33,38},{4,18,20,39,47},{4,18,20,11,23},{4,21,23,39,47},{6,33,35,41,47},{8,44,47,45,47},{3,12,17,4,6},{6,33,35,6,12},{3,14,15,17,47},{3,16,17,39,47},{6,30,32,7,12},{6,30,35,16,40},{7,36,41,16,42},{7,36,41,9,10},{3,12,17,12,16},{1,0,3,46,47},{8,45,47,3,5},{7,39,41,0,5},{8,43,47,6,44},{2,6,11,8,11},{7,36,41,45,47},{1,4,5,43,47},{2,6,8,43,47},{8,46,47,0,2},{2,9,11,43,47},{2,9,11,0,4},{5,24,26,43,47},{5,24,29,10,12},{5,27,29,0,6},{5,27,29,43,47}},
 {{1,0,5,0,2},{2,6,11,0,6},{3,12,14,0,15},{4,18,19,0,14},{5,24,29,0,10},{6,30,32,0,13},{7,36,41,0,6},{8,42,43,0,47},{4,18,18,27,31},{2,6,8,41,42},{3,12,14,36,40},{7,36,38,41,42},{5,24,27,21,29},{6,33,35,0,12},{1,0,5,44,44},{4,20,21,0,26},{4,18,19,36,47},{2,6,8,11,13},{7,39,41,41,43},{5,28,29,21,31},{3,12,17,16,25},{2,9,11,41,42},{3,15,17,36,39},{5,24,29,15,17},{7,36,41,10,11},{6,30,30,39,47},{6,33,33,40,47},{1,0,1,46,47},{1,0,5,6,8},{4,18,19,19,26},{4,22,23,0,26},{2,6,11,14,40},{4,18,23,32,35},{4,20,23,36,47},{7,36,38,43,47},{2,6,8,43,43},{3,15,17,0,15},{3,15,17,40,47},{5,24,27,30,47},{8,44,47,0,47},{7,39,41,44,47},{7,36,41,7,9},{5,24,29,18,20},{6,32,32,39,47},{5,28,29,32,47},{3,12,17,26,35},{2,6,11,7,10},{2,9,11,43,47},{6,35,35,40,47},{3,12,14,41,47},{5,24,29,11,14},{7,36,41,12,40},{6,33,35,13,39},{6,30,32,14,38},{6,31,31,39,47},{1,2,5,46,47},{4,19,23,27,31},{2,6,8,44,47},{6,34,34,40,47},{1,0,5,3,5},{4,18,19,15,18},{1,0,5,45,45},{2,9,11,11,13},{1,0,5,9,43}},
 {{1,12,14,56,57},{2,33,35,56,57},{3,12,14,0,6},{4,18,20,0,5},{5,24,26,0,7},{6,30,35,0,3},{7,21,23,48,49},{8,24,26,48,51},{5,27,29,0,6},{4,18,18,32,47},{5,24,26,38,38},{5,27,27,38,40},{3,15,17,0,6},{4,21,23,32,37},{4,21,23,0,6},{5,24,26,40,40},{5,27,29,41,42},{5,24,26,14,27},{6,30,32,43,47},{3,15,17,39,41},{5,27,29,13,17},{3,12,14,40,42},{4,21,23,39,39},{4,21,23,12,14},{1,12,12,61,63},{4,19,19,32,47},{4,18,20,11,13},{2,33,33,60,63},{5,24,26,43,44},{7,21,23,52,53},{8,24,26,52,53},{5,28,28,38,40},{5,24,26,28,33},{5,24,24,39,39},{5,27,29,43,44},{5,24,26,8,13},{6,30,35,4,42},{4,21,23,40,47},{3,15,17,42,47},{4,20,20,32,47},{5,27,29,18,37},{3,12,14,43,47},{6,33,35,43,47},{5,27,29,7,12},{3,15,17,7,38},{3,12,14,7,39},{1,13,14,61,63},{4,21,23,38,38},{4,21,23,7,11},{4,21,23,15,31},{5,29,29,38,40},{4,18,20,14,31},{2,34,35,60,63},{1,12,14,58,60},{4,18,20,6,10},{8,24,26,54,55},{5,24,26,41,42},{7,21,23,54,55},{5,27,29,45,47},{2,33,35,58,59},{5,24,26,45,47},{5,25,26,39,39},{5,24,26,34,37},{7,21,23,50,51}},
 {{1,24,26,56,56},{2,21,21,56,57},{3,27,27,56,58},{4,18,20,0,40},{5,24,26,0,45},{6,18,20,48,48},{7,21,23,0,40},{8,21,23,43,43},{1,24,24,59,59},{2,21,21,59,59},{3,29,29,56,58},{6,18,20,52,52},{4,18,20,44,44},{3,28,28,56,58},{6,18,18,54,54},{5,27,29,0,45},{1,24,24,58,58},{2,22,22,56,57},{2,22,22,59,59},{1,25,25,59,59},{6,18,20,50,50},{8,21,23,45,46},{3,29,29,60,60},{3,28,28,60,60},{2,23,23,56,57},{2,23,23,59,59},{1,26,26,59,59},{4,18,20,42,42},{1,25,25,58,58},{4,18,20,46,46},{7,21,23,41,41},{6,18,20,55,55},{5,24,26,46,46},{5,27,29,46,47},{6,18,19,53,53},{3,27,27,59,59},{1,26,26,58,58},{3,29,29,59,59},{6,18,20,51,51},{3,28,28,59,59},{8,21,23,47,47},{6,18,20,49,49},{1,24,26,57,57},{4,18,20,43,43},{7,21,23,42,42},{8,21,23,44,44},{4,18,20,47,47},{5,24,26,47,47},{6,19,20,54,54},{2,21,21,58,58},{2,22,22,58,58},{2,23,23,58,58},{1,24,24,60,63},{2,21,21,60,63},{2,22,22,60,63},{1,25,25,60,63},{2,23,23,60,63},{1,26,26,60,63},{3,27,27,60,63},{4,18,20,41,41},{3,29,29,61,63},{3,28,28,61,63},{4,18,20,45,45},{6,20,20,53,53}},
 {{1,0,2,0,15},{2,6,7,0,10},{3,12,14,0,4},{4,18,23,0,1},{5,24,26,0,5},{6,30,32,0,3},{7,36,37,0,47},{8,42,46,0,2},{1,0,5,24,26},{2,9,10,0,7},{3,12,14,10,13},{4,18,21,8,10},{1,0,1,16,18},{1,0,1,32,34},{2,6,8,17,23},{2,9,11,14,16},{3,12,13,16,47},{3,15,17,0,2},{5,24,25,6,47},{4,18,19,11,47},{6,33,35,0,2},{8,42,47,3,15},{4,18,20,4,7},{1,0,3,29,31},{1,0,2,19,23},{3,12,15,14,15},{1,4,4,0,15},{1,0,5,35,36},{2,9,11,8,10},{2,6,8,11,13},{3,15,17,3,5},{2,6,8,24,25},{2,9,11,21,47},{5,27,29,0,2},{3,12,14,5,9},{5,26,29,6,47},{3,14,17,16,47},{7,38,41,0,47},{4,20,23,11,47},{6,30,32,4,47},{4,18,23,2,3},{8,42,47,16,47},{1,0,5,27,28},{6,33,35,3,47},{4,22,23,8,10},{8,47,47,0,2},{4,21,23,4,7},{1,3,5,19,23},{3,15,17,10,13},{1,2,5,16,18},{1,0,5,37,47},{1,3,3,0,15},{1,4,5,29,31},{2,6,8,26,47},{2,8,8,0,10},{2,9,11,11,13},{5,27,29,3,5},{3,15,17,6,9},{2,11,11,0,7},{2,9,11,17,20},{1,5,5,0,15},{3,16,17,14,15},{2,6,8,14,16},{1,2,5,32,34}},
 {{1,0,2,0,22},{2,6,6,0,47},{3,-12,-11,32,33},{4,-9,-9,40,42},{5,-6,-6,40,42},{6,-3,-3,40,41},{7,0,2,28,31},{8,3,5,0,23},{3,-12,-12,36,36},{4,-9,-9,45,45},{5,-6,-6,45,46},{6,-2,-2,40,41},{3,-11,-11,36,36},{3,-10,-10,32,32},{4,-9,-9,47,47},{4,-9,-7,43,43},{2,8,9,0,20},{6,-2,-1,42,43},{5,-6,-5,43,44},{5,-6,-6,47,47},{7,0,5,32,34},{6,-3,-3,44,45},{4,-9,-9,46,46},{3,-12,-12,35,35},{3,-12,-12,38,38},{3,-10,-10,36,37},{4,-8,-8,40,42},{3,-10,-10,34,34},{2,8,11,21,22},{5,-4,-4,45,46},{1,0,2,23,24},{5,-5,-5,40,42},{4,-9,-9,44,44},{6,-3,-3,46,47},{4,-7,-7,40,42},{6,-1,-1,40,41},{8,3,5,24,27},{6,-2,-1,44,47},{7,0,5,35,47},{4,-8,-8,46,46},{4,-7,-7,47,47},{7,3,5,28,31},{2,7,7,0,47},{3,-11,-11,37,39},{3,-10,-10,33,33},{5,-4,-4,43,44},{6,-3,-3,42,43},{5,-4,-4,47,47},{3,-11,-11,35,35},{3,-12,-11,34,34},{3,-12,-12,37,37},{3,-12,-12,39,39},{4,-8,-7,45,45},{5,-4,-4,40,42},{3,-10,-10,38,39},{4,-7,-7,46,46},{4,-8,-8,47,47},{1,0,2,25,27},{5,-5,-5,45,46},{2,10,11,0,20},{2,8,11,23,47},{4,-8,-7,44,44},{5,-5,-5,47,47},{3,-10,-10,35,35}},
 {{1,36,39,38,40},{2,42,44,34,36},{3,34,34,0,40},{4,18,22,0,47},{5,24,26,0,46},{6,30,31,0,45},{7,36,39,0,30},{8,42,46,0,19},{8,42,42,26,29},{7,36,39,31,31},{6,30,30,46,47},{3,35,35,0,38},{8,42,44,22,23},{5,24,25,47,47},{1,36,41,44,44},{8,42,44,30,31},{2,42,43,37,47},{7,40,40,31,37},{7,41,41,0,26},{6,33,33,0,43},{8,42,43,24,25},{6,32,32,46,47},{3,35,35,41,44},{3,34,34,43,44},{5,27,27,47,47},{5,28,28,0,46},{1,36,36,46,47},{8,45,47,26,27},{8,42,44,32,33},{8,42,47,20,20},{1,36,36,41,43},{2,46,47,37,47},{7,40,40,0,28},{2,45,47,34,36},{7,41,41,31,37},{7,36,39,32,37},{3,35,35,45,47},{8,44,47,24,25},{3,34,34,45,47},{7,41,41,27,30},{6,32,32,0,45},{6,33,33,46,47},{8,45,47,22,23},{6,33,33,44,45},{6,31,31,46,47},{1,37,41,46,47},{8,43,44,26,29},{5,27,27,0,46},{5,28,29,47,47},{5,26,26,47,47},{7,40,40,29,30},{3,35,35,39,40},{3,34,34,41,42},{5,29,29,0,46},{8,47,47,0,19},{8,45,47,32,33},{2,44,45,37,47},{8,45,47,30,31},{8,45,47,28,29},{1,40,41,38,40},{1,36,41,45,45},{1,37,41,41,43},{8,42,47,21,21},{4,23,23,0,47}},
 {{1,33,35,56,56},{2,36,38,56,56},{3,36,38,48,48},{4,39,41,48,48},{5,42,43,36,39},{6,42,43,25,25},{7,36,41,0,47},{8,42,46,0,19},{5,42,42,43,47},{1,33,33,62,62},{5,45,47,43,45},{8,42,43,22,24},{2,36,36,62,62},{6,42,44,29,31},{3,36,38,52,53},{5,42,44,40,42},{4,39,41,52,52},{1,33,33,63,63},{5,44,44,43,45},{8,42,47,20,20},{6,45,47,29,31},{3,36,38,54,54},{1,33,33,59,61},{2,36,36,59,61},{2,37,37,62,63},{5,46,46,40,42},{4,39,41,54,54},{8,44,47,22,22},{6,44,45,25,28},{5,46,47,36,38},{3,36,38,50,50},{4,39,41,50,50},{5,45,45,46,47},{1,34,34,63,63},{5,43,43,43,47},{8,47,47,0,19},{3,36,38,55,55},{1,34,34,62,62},{2,38,38,62,63},{8,44,47,23,24},{5,44,44,46,47},{6,42,44,32,35},{6,45,47,32,35},{1,33,35,57,58},{2,36,38,57,58},{5,47,47,40,42},{6,42,43,26,28},{5,46,47,39,39},{4,39,41,55,55},{8,42,47,21,21},{5,46,47,46,47},{1,35,35,63,63},{5,45,45,40,42},{3,36,38,51,51},{4,39,41,51,51},{1,34,35,59,61},{2,37,38,59,61},{3,36,38,49,49},{4,39,41,49,49},{4,39,41,53,53},{2,36,36,63,63},{1,35,35,62,62},{5,44,45,36,39},{6,46,47,25,28}},
 {{1,18,20,26,32},{2,6,11,0,13},{3,12,17,0,9},{4,18,23,0,5},{5,24,26,0,11},{6,30,35,0,4},{7,36,39,0,18},{8,42,47,0,5},{5,24,25,22,25},{3,12,17,27,31},{8,42,47,22,25},{2,6,11,25,27},{6,30,32,22,33},{7,36,38,30,35},{1,18,20,39,43},{4,18,23,12,17},{5,24,29,31,39},{5,24,29,12,17},{3,12,14,16,26},{3,12,17,37,40},{8,42,47,11,17},{8,42,44,31,47},{2,6,11,32,35},{2,6,11,18,19},{6,33,35,22,34},{6,30,31,9,21},{7,39,41,30,34},{7,36,38,19,29},{4,18,23,18,21},{5,26,29,22,30},{5,27,29,0,11},{1,21,23,26,38},{1,21,23,39,47},{4,18,23,6,11},{3,12,15,41,47},{5,24,29,18,21},{5,24,29,40,47},{3,15,17,16,21},{3,12,17,10,15},{8,42,47,18,21},{8,42,47,26,30},{2,6,11,22,24},{2,6,11,28,29},{8,42,47,6,10},{3,12,17,32,36},{8,45,47,31,47},{2,6,11,36,47},{2,6,11,14,17},{6,30,35,5,8},{6,33,35,35,47},{6,30,32,34,47},{6,32,35,9,21},{7,39,41,35,47},{7,40,41,0,18},{7,36,38,36,47},{7,39,41,19,29},{5,24,25,26,30},{1,18,20,33,38},{3,16,17,41,47},{3,15,17,22,26},{2,6,11,20,21},{2,6,11,30,31},{4,18,23,22,25},{1,18,20,44,47}},
 {{1,33,35,0,4},{2,6,11,0,13},{3,12,15,0,7},{4,18,20,0,2},{5,24,29,0,2},{6,30,32,0,4},{7,36,38,0,8},{8,42,45,0,1},{5,24,26,30,40},{8,42,44,28,40},{2,6,11,25,27},{7,36,38,28,40},{3,12,17,20,31},{4,18,20,14,37},{1,33,35,30,38},{6,30,32,30,33},{5,27,29,30,40},{5,24,29,8,15},{8,42,47,6,14},{8,42,44,41,47},{2,6,11,18,21},{7,39,41,0,8},{2,6,11,32,35},{3,12,17,8,10},{7,39,41,28,40},{3,12,17,41,43},{4,18,19,3,13},{4,18,19,38,47},{1,33,35,12,19},{6,30,32,12,18},{6,30,32,39,43},{1,33,35,39,43},{5,24,29,16,29},{8,42,47,2,5},{5,24,26,41,47},{5,27,29,41,47},{5,24,29,3,7},{8,45,47,41,47},{8,45,47,28,40},{8,42,47,15,27},{2,6,11,22,24},{2,6,11,28,31},{7,39,41,9,27},{4,20,23,3,13},{7,39,41,41,47},{3,12,17,44,47},{3,12,17,11,19},{7,36,38,9,27},{2,6,11,14,17},{4,21,23,14,37},{3,16,17,0,7},{7,36,38,41,47},{3,12,17,32,40},{2,6,11,36,47},{4,20,23,38,47},{4,21,23,0,2},{1,33,35,44,47},{6,30,32,44,47},{8,46,47,0,1},{6,30,32,5,11},{1,33,35,5,11},{1,33,35,20,29},{6,30,32,19,29},{6,30,32,34,38}},
 {{1,12,14,25,29},{2,18,20,24,28},{3,12,15,0,11},{4,18,21,0,10},{5,24,29,0,14},{6,30,35,0,20},{7,36,38,0,18},{8,42,44,0,14},{8,45,47,0,12},{3,12,14,16,19},{1,12,17,34,35},{5,24,29,24,26},{7,36,38,25,30},{2,21,23,24,28},{4,18,20,15,18},{8,42,44,24,27},{8,45,47,25,32},{3,12,17,12,13},{1,12,15,38,47},{1,15,17,25,28},{3,15,17,16,20},{5,24,29,18,20},{7,39,41,0,19},{7,39,41,25,29},{5,24,26,30,47},{6,30,33,24,47},{2,21,23,34,38},{4,21,23,15,18},{2,18,20,33,36},{4,18,23,11,12},{8,42,44,33,47},{8,45,47,17,24},{8,42,44,15,18},{8,45,47,33,36},{3,12,14,20,24},{1,12,14,30,33},{3,12,17,14,15},{1,12,17,36,37},{3,16,17,0,11},{1,16,17,38,47},{5,24,29,15,17},{5,24,29,21,23},{6,30,35,21,23},{5,24,29,27,29},{3,15,17,21,24},{1,15,17,29,33},{7,36,38,19,24},{7,36,38,31,47},{7,39,41,20,24},{7,39,41,30,47},{5,27,29,30,47},{2,21,23,29,33},{6,34,35,24,47},{2,21,23,39,47},{2,18,20,29,32},{4,18,20,19,23},{4,22,23,0,10},{4,18,23,13,14},{2,18,20,37,47},{4,21,23,19,23},{8,45,47,13,16},{8,42,44,28,32},{8,45,47,37,47},{8,42,44,19,23}},
 {{1,0,2,0,11},{2,6,11,0,11},{3,12,12,0,19},{4,18,20,0,20},{5,24,26,0,20},{6,30,35,0,19},{7,36,39,0,17},{8,42,44,0,12},{1,0,5,26,31},{8,45,47,0,10},{2,6,11,28,31},{7,36,41,25,28},{3,12,17,24,27},{6,30,35,25,26},{1,0,2,38,42},{1,3,5,0,7},{4,21,23,0,24},{5,27,29,0,24},{8,45,47,24,35},{8,42,44,25,36},{2,6,8,17,27},{7,36,39,33,47},{2,6,11,36,39},{7,36,38,18,24},{3,12,12,30,47},{3,12,17,20,20},{6,30,35,21,22},{6,30,35,29,29},{1,3,5,38,42},{1,3,5,15,20},{1,0,2,32,37},{4,18,20,25,47},{5,24,26,25,47},{4,21,23,25,47},{5,27,29,25,47},{1,0,2,12,16},{8,45,47,11,23},{8,45,47,36,47},{2,9,11,17,27},{8,42,44,13,24},{8,42,44,37,47},{7,36,41,29,32},{3,13,17,0,19},{7,40,41,0,17},{2,6,11,32,35},{2,6,11,12,16},{7,40,41,33,47},{2,6,11,40,47},{3,13,17,30,47},{7,39,41,18,24},{3,12,17,28,29},{3,12,17,21,23},{6,30,35,20,20},{6,30,35,30,47},{1,3,5,32,37},{1,0,2,43,47},{1,3,5,43,47},{1,3,5,8,14},{1,3,5,21,25},{1,0,2,17,25},{6,30,35,23,24},{6,30,35,27,28},{4,18,20,21,24},{5,24,26,21,24}},
 {{1,0,0,0,2},{2,6,6,0,9},{3,12,17,0,21},{4,0,2,17,30},{5,36,37,25,30},{6,42,44,17,22},{7,36,38,0,14},{8,42,44,0,3},{2,6,11,19,22},{1,3,3,0,4},{4,0,3,43,45},{7,36,37,15,18},{5,36,38,35,47},{2,6,8,39,41},{8,45,47,0,1},{6,42,47,35,43},{2,6,11,10,11},{3,12,17,26,29},{4,0,5,31,37},{1,3,5,5,7},{1,0,2,3,5},{4,0,5,46,46},{7,40,41,0,8},{2,6,10,32,38},{5,40,40,35,47},{2,6,10,12,18},{6,45,47,17,22},{8,45,47,4,9},{5,38,38,25,34},{7,38,38,15,24},{8,42,44,6,9},{6,42,47,44,45},{2,6,11,42,47},{2,8,11,0,9},{3,12,17,22,25},{3,12,17,30,47},{1,3,5,8,16},{2,11,11,12,18},{4,3,5,17,30},{4,4,5,43,45},{5,39,41,25,34},{7,39,41,15,24},{1,0,2,6,16},{4,0,5,38,42},{7,39,39,0,14},{1,1,2,0,2},{2,9,11,39,41},{5,39,39,35,47},{6,42,47,46,47},{2,11,11,32,38},{8,45,47,10,16},{8,42,44,10,16},{7,40,41,9,14},{4,0,5,47,47},{2,6,11,23,31},{5,41,41,35,47},{6,42,44,23,34},{6,45,47,23,34},{8,45,47,2,3},{2,7,7,0,9},{1,4,5,0,4},{8,42,44,4,5},{7,36,37,19,24},{5,36,37,31,34}},
 {{1,0,5,0,11},{2,6,7,0,15},{3,57,57,16,20},{4,60,60,32,35},{5,57,59,24,28},{6,54,55,24,31},{7,36,38,0,12},{8,42,43,0,6},{7,36,36,25,29},{8,42,44,28,33},{7,36,38,35,38},{2,6,11,24,27},{7,36,41,16,17},{8,42,43,41,44},{8,45,47,0,1},{1,0,5,24,27},{7,36,37,30,31},{2,6,11,32,35},{7,40,40,0,15},{7,36,41,39,40},{2,6,11,16,19},{7,36,41,21,22},{8,42,44,45,47},{8,45,47,28,33},{8,42,44,7,17},{8,45,47,7,18},{1,0,2,16,23},{1,0,5,32,35},{7,36,39,13,14},{3,58,59,16,17},{7,37,41,25,26},{2,6,11,36,47},{7,39,41,35,38},{4,60,62,36,39},{5,57,59,29,31},{7,38,41,30,34},{7,36,41,18,19},{2,6,11,20,23},{2,6,11,28,31},{2,8,11,0,15},{6,56,56,24,31},{7,36,41,41,47},{8,45,47,45,47},{8,42,44,18,27},{7,36,41,23,24},{7,41,41,0,15},{8,42,44,34,40},{8,45,47,34,40},{8,45,47,2,6},{8,44,47,41,44},{8,45,47,19,27},{8,44,44,0,6},{1,3,5,16,23},{1,0,5,28,31},{1,0,5,12,15},{1,0,5,36,47},{7,37,41,27,29},{4,61,62,32,35},{7,39,39,0,12},{7,36,41,20,20},{7,36,39,15,15},{3,58,59,18,23},{7,36,37,32,34},{3,57,57,21,23}},
 {{1,51,53,24,25},{2,60,62,40,41},{3,51,53,16,17},{4,57,58,32,34},{5,45,47,0,2},{6,36,38,24,26},{7,36,41,0,10},{8,42,43,0,6},{8,42,44,25,28},{5,45,47,24,26},{6,36,39,31,33},{7,36,37,17,23},{8,42,44,38,40},{8,42,44,12,14},{5,45,47,38,40},{5,45,47,10,12},{6,40,40,31,47},{7,36,41,13,14},{6,39,41,24,27},{7,39,41,17,19},{1,51,53,28,29},{2,60,62,44,45},{3,51,53,20,21},{4,57,59,35,36},{8,42,44,32,34},{8,42,44,18,20},{5,45,47,44,45},{8,42,43,43,47},{5,45,47,17,20},{5,45,47,5,6},{5,45,47,31,34},{8,42,44,7,8},{6,36,38,27,30},{6,36,39,34,47},{6,41,41,31,47},{7,36,41,15,16},{7,36,41,11,12},{7,38,38,17,23},{7,39,41,20,23},{6,39,41,28,30},{4,59,59,32,34},{3,51,53,22,23},{1,51,53,26,27},{2,60,62,46,47},{1,51,53,30,31},{5,45,47,3,4},{8,42,44,9,11},{8,42,44,41,42},{2,60,62,42,43},{3,51,53,18,19},{8,42,44,21,24},{8,42,44,29,31},{5,45,47,46,47},{5,45,47,13,16},{4,57,59,37,39},{5,45,47,27,30},{5,45,47,41,43},{8,42,44,15,17},{8,42,44,35,37},{5,45,47,21,23},{5,45,47,35,37},{8,44,44,43,47},{5,45,47,7,9},{8,44,44,0,6}},
 {{1,0,5,0,4},{2,6,8,0,7},{3,12,14,0,6},{4,18,19,0,23},{5,24,29,0,15},{6,30,35,0,4},{7,36,38,0,12},{8,42,44,0,11},{7,36,41,23,26},{8,45,47,0,11},{6,30,35,28,33},{1,0,5,24,32},{5,24,26,37,41},{2,6,11,15,20},{4,18,20,38,41},{3,12,17,19,28},{7,36,41,13,18},{7,36,38,31,47},{8,42,44,24,35},{8,45,47,24,35},{6,30,32,37,47},{1,0,2,38,47},{6,30,32,12,27},{1,0,5,10,14},{5,27,29,37,41},{5,24,26,27,36},{2,9,11,0,7},{4,21,23,38,41},{2,6,11,35,41},{3,12,17,37,41},{3,12,17,7,11},{4,18,20,24,37},{7,39,41,31,47},{7,39,41,0,12},{7,36,41,19,22},{8,42,44,36,47},{7,36,41,27,30},{8,45,47,12,23},{8,42,44,12,23},{8,45,47,36,47},{6,30,35,34,36},{1,0,5,5,9},{6,33,35,12,27},{1,0,5,33,37},{1,3,5,38,47},{6,30,35,5,11},{1,0,5,15,23},{5,24,26,42,47},{6,33,35,37,47},{5,27,29,42,47},{5,27,29,27,36},{5,24,29,16,26},{4,21,23,42,47},{3,12,17,42,47},{2,6,8,8,14},{2,9,11,8,14},{2,6,11,21,34},{3,12,17,12,18},{4,18,20,42,47},{2,6,11,42,47},{4,21,23,24,37},{4,20,23,0,23},{3,15,17,0,6},{3,12,17,29,36}},
 {{1,0,2,0,9},{2,6,11,0,5},{3,12,14,0,10},{4,18,20,0,10},{5,24,26,0,9},{6,30,32,0,9},{7,36,38,0,11},{8,42,47,0,5},{3,15,17,0,10},{4,21,23,0,9},{5,27,29,0,9},{6,30,32,21,35},{2,6,11,25,29},{7,36,38,24,34},{1,0,5,22,24},{3,12,14,23,28},{3,15,17,23,28},{8,42,47,23,31},{4,18,20,22,32},{4,21,23,21,31},{5,27,29,20,31},{5,24,26,20,31},{6,33,35,21,35},{6,33,35,0,9},{7,36,38,35,47},{2,6,11,37,41},{2,6,11,13,19},{7,36,41,12,18},{1,0,5,28,38},{1,3,5,0,8},{3,12,14,35,47},{3,15,17,35,47},{8,42,47,6,22},{3,12,14,11,16},{3,15,17,11,16},{8,42,47,32,47},{4,18,20,11,21},{4,21,23,32,47},{4,18,20,33,47},{4,21,23,10,20},{5,24,26,32,47},{5,27,29,32,47},{6,33,35,36,47},{5,27,29,10,19},{5,24,26,10,19},{6,33,35,10,20},{7,39,41,35,47},{6,30,32,10,20},{6,30,32,36,47},{2,6,11,42,47},{2,6,11,6,12},{2,6,11,20,24},{2,6,11,30,36},{7,39,41,24,34},{7,39,41,0,11},{7,36,41,19,23},{1,3,5,9,21},{1,0,5,39,47},{1,0,5,25,27},{1,0,2,10,21},{3,12,14,17,22},{3,15,17,17,22},{3,12,14,29,34},{3,15,17,29,34}},
 {{1,0,5,0,6},{2,6,8,0,7},{3,12,14,0,10},{4,18,20,0,15},{5,24,26,0,10},{6,30,32,0,16},{7,36,38,0,7},{8,42,47,0,6},{7,36,41,30,35},{2,6,11,24,34},{8,42,44,25,35},{6,30,32,28,38},{4,18,23,26,32},{1,0,2,28,37},{3,12,14,24,36},{5,24,29,24,28},{7,36,38,41,47},{7,39,41,0,8},{8,42,44,13,24},{2,6,8,8,23},{6,33,35,0,15},{2,6,8,42,47},{6,33,35,28,37},{8,45,47,25,36},{4,18,21,16,25},{4,18,20,39,47},{1,3,5,28,37},{1,0,5,17,22},{5,24,26,36,47},{3,12,14,11,23},{3,15,17,24,36},{5,27,29,0,10},{7,39,41,41,47},{7,39,41,9,29},{2,9,11,42,47},{8,45,47,13,24},{7,36,41,36,40},{7,36,38,8,29},{6,33,35,38,47},{8,42,47,7,12},{2,9,11,8,23},{6,33,35,16,27},{2,9,11,0,7},{6,30,32,17,27},{8,45,47,37,47},{8,42,44,36,47},{2,6,11,35,41},{6,30,32,39,47},{4,22,23,16,25},{4,21,23,0,15},{4,21,23,39,47},{1,3,5,38,47},{4,18,23,33,38},{1,0,2,38,47},{1,0,5,7,16},{1,0,5,23,27},{5,27,29,36,47},{3,15,17,0,10},{3,15,17,11,23},{5,24,29,29,35},{3,15,17,37,47},{5,27,29,11,23},{5,24,26,11,23},{3,12,14,37,47}},
 {{1,0,2,0,4},{2,6,11,0,19},{3,42,42,48,51},{4,3,5,48,50},{5,0,0,48,50},{6,39,41,48,49},{7,36,41,0,13},{8,42,45,0,2},{8,42,44,22,28},{1,0,2,23,29},{8,42,44,37,42},{8,42,44,8,14},{7,36,38,26,33},{1,0,5,37,39},{1,0,2,10,15},{2,6,8,26,31},{3,42,42,52,55},{8,45,47,22,29},{8,45,47,8,14},{8,42,44,3,7},{8,42,47,43,45},{4,3,5,53,53},{7,36,38,18,25},{7,36,41,34,37},{1,3,5,23,29},{1,0,2,43,47},{5,0,2,51,51},{1,0,2,16,22},{6,39,41,53,53},{1,3,5,0,3},{2,6,11,32,34},{2,6,8,20,25},{3,44,44,48,51},{8,46,47,0,2},{3,43,44,52,55},{8,42,44,29,36},{8,42,47,46,47},{8,45,47,15,21},{8,45,47,30,36},{4,3,5,51,52},{8,42,44,15,21},{7,36,41,14,17},{7,36,41,38,47},{7,39,41,26,33},{7,39,41,18,25},{8,45,47,37,42},{5,0,2,52,55},{1,0,5,40,42},{4,3,5,54,55},{8,45,47,3,7},{1,0,2,30,36},{1,3,5,16,22},{1,0,2,5,9},{1,3,5,30,36},{6,39,41,50,52},{1,3,5,10,15},{1,3,5,43,47},{3,43,43,48,51},{5,1,2,48,50},{6,39,41,54,55},{1,3,5,4,9},{2,6,11,35,47},{2,9,11,26,31},{2,9,11,20,25}},
 {{1,0,5,0,7},{2,6,11,0,14},{3,12,14,0,20},{4,18,20,0,20},{5,24,26,0,20},{6,30,32,0,20},{7,36,41,0,11},{8,42,44,0,17},{1,0,5,26,31},{7,36,38,29,37},{8,42,44,31,39},{2,6,8,25,30},{6,30,32,27,31},{3,15,17,0,20},{4,21,23,0,20},{5,27,29,0,20},{1,0,5,14,19},{1,0,5,38,42},{7,36,41,19,23},{8,45,47,31,39},{7,36,41,38,41},{8,42,47,18,23},{2,6,8,19,24},{2,6,11,31,34},{6,30,35,32,35},{6,33,35,0,20},{3,12,14,25,28},{4,18,20,25,28},{5,24,26,25,28},{3,15,17,25,28},{4,21,23,25,28},{5,27,29,25,28},{1,0,5,20,25},{1,0,5,32,37},{1,0,5,8,13},{1,0,5,43,47},{7,36,41,24,28},{8,42,44,40,47},{7,36,41,12,18},{7,36,41,42,47},{8,42,47,24,30},{7,39,41,29,37},{8,45,47,40,47},{8,45,47,0,17},{6,30,35,36,47},{2,6,11,15,18},{2,6,11,35,47},{2,9,11,25,30},{2,9,11,19,24},{6,33,35,21,26},{6,30,32,21,26},{6,33,35,27,31},{3,12,14,21,24},{4,18,20,21,24},{5,24,26,21,24},{3,15,17,21,24},{4,21,23,21,24},{5,27,29,21,24},{3,12,14,29,47},{4,18,20,29,47},{5,24,26,29,47},{3,15,17,29,47},{4,21,23,29,47},{5,27,29,29,47}},
 {{1,0,2,0,2},{2,6,6,0,23},{3,30,32,25,28},{4,3,5,0,8},{5,36,38,20,31},{6,30,35,0,11},{7,36,38,0,7},{8,42,44,0,2},{8,42,44,14,37},{2,8,8,0,24},{3,30,35,32,33},{6,30,32,18,20},{4,3,5,18,25},{7,36,41,8,8},{5,36,41,41,41},{1,0,2,16,21},{8,42,43,3,4},{8,42,43,38,45},{2,6,7,24,33},{2,8,8,25,47},{3,33,33,25,31},{6,33,33,18,24},{3,30,35,36,37},{6,30,35,14,15},{8,44,47,3,5},{5,36,41,44,47},{4,3,4,9,17},{7,36,41,11,19},{1,0,2,5,9},{4,3,5,38,47},{8,45,47,14,37},{7,40,41,0,7},{1,0,2,33,47},{5,36,41,32,40},{2,7,7,0,15},{8,44,47,38,47},{2,6,7,34,47},{2,9,9,0,24},{2,9,9,25,47},{8,45,45,0,2},{6,30,32,21,24},{3,30,32,29,31},{3,30,35,34,35},{5,36,41,42,43},{6,30,35,16,17},{7,36,41,9,10},{3,34,35,25,31},{6,34,35,18,24},{4,5,5,9,17},{8,46,47,0,2},{7,39,39,0,7},{3,30,35,38,47},{8,42,43,5,13},{8,44,47,6,13},{4,3,5,26,37},{1,0,2,3,4},{2,10,11,0,24},{2,10,11,25,47},{8,42,43,46,47},{2,7,7,16,23},{5,39,41,20,31},{1,0,2,10,15},{6,30,35,12,13},{1,0,2,22,32}},
 {{1,0,2,0,3},{2,6,6,0,12},{3,8,11,0,17},{4,3,5,0,7},{5,36,38,25,29},{6,30,35,0,47},{7,36,39,0,11},{8,42,47,0,10},{2,6,6,26,35},{3,8,8,25,28},{8,42,44,24,32},{1,0,2,30,35},{4,3,5,30,35},{7,36,38,16,19},{5,36,41,34,35},{2,7,7,26,33},{2,6,7,15,17},{3,8,8,29,31},{3,8,8,21,24},{8,45,47,24,33},{1,0,2,13,23},{4,3,5,13,23},{8,42,44,15,23},{1,0,2,42,45},{4,3,5,40,41},{7,36,41,12,13},{5,36,39,38,47},{5,39,41,25,28},{7,39,41,16,20},{2,7,7,34,36},{2,6,7,18,21},{2,6,6,36,37},{3,9,11,25,28},{3,9,11,21,24},{3,8,11,32,47},{2,6,7,13,14},{3,8,8,18,20},{8,45,47,34,47},{4,3,5,24,29},{1,0,2,4,12},{1,0,2,24,29},{1,0,2,36,41},{8,45,47,15,23},{8,42,44,33,47},{8,42,47,11,14},{4,3,5,8,12},{4,3,3,42,47},{4,3,5,36,39},{1,0,2,46,47},{7,36,38,20,24},{5,36,38,30,33},{7,36,41,14,15},{5,36,41,36,37},{7,40,41,0,11},{5,40,41,38,47},{2,6,7,22,25},{2,7,7,37,47},{7,39,41,21,24},{5,39,41,29,33},{2,7,7,0,12},{4,4,5,42,47},{2,6,6,38,47},{3,9,11,29,31},{3,9,11,18,20}},
 {{1,0,0,0,2},{2,6,11,0,47},{3,0,2,25,26},{4,3,3,0,6},{5,3,4,25,27},{6,3,4,12,14},{7,3,4,38,39},{8,0,1,9,11},{3,0,1,40,42},{5,3,4,32,34},{6,3,5,18,19},{8,0,2,16,17},{1,0,0,5,8},{4,3,4,9,9},{7,3,3,41,42},{3,0,0,45,47},{3,0,2,33,34},{1,1,2,0,3},{6,3,4,15,17},{5,3,4,35,37},{4,4,5,0,7},{7,4,5,41,41},{3,0,1,43,44},{8,0,2,20,21},{8,0,2,12,13},{6,3,4,22,24},{5,3,5,28,29},{3,0,1,37,39},{7,5,5,38,38},{4,5,5,9,10},{3,1,2,45,45},{1,2,2,5,5},{3,0,2,29,30},{1,1,2,4,4},{3,1,2,46,47},{6,5,5,12,14},{5,5,5,35,37},{3,2,2,43,44},{8,0,2,14,15},{6,3,5,20,21},{5,3,5,30,31},{4,4,5,8,8},{4,3,4,10,11},{8,0,2,22,24},{7,3,4,40,40},{7,4,5,42,47},{4,3,3,7,8},{7,3,3,43,47},{8,0,2,18,19},{3,0,2,31,32},{1,1,1,5,8},{1,0,0,3,4},{3,0,2,35,36},{3,2,2,40,42},{5,5,5,32,34},{6,5,5,15,17},{8,2,2,9,11},{3,2,2,37,39},{5,5,5,25,27},{6,5,5,22,24},{3,0,2,27,28},{4,5,5,11,11},{7,5,5,39,40},{1,2,2,6,8}},
 {{1,0,5,0,20},{2,0,5,26,26},{3,0,5,23,23},{4,0,5,29,31},{5,0,5,32,33},{6,0,5,21,21},{7,0,5,24,24},{8,0,5,27,27},{6,0,5,22,22},{7,0,5,25,25},{8,0,5,28,28},{5,0,5,34,47},false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false,false},
 {{1,0,2,0,5},{2,6,8,0,8},{3,12,14,0,10},{4,18,23,0,5},{5,24,26,0,11},{6,30,35,0,11},{7,36,41,0,16},{8,24,29,26,31},{1,0,1,22,25},{3,12,14,21,33},{4,18,23,22,25},{6,30,35,28,31},{2,9,11,0,9},{7,36,37,25,29},{8,24,26,38,42},{5,27,29,0,7},{1,0,5,31,39},{1,0,5,12,17},{6,30,32,18,27},{4,18,23,11,17},{3,12,14,11,20},{3,15,17,21,32},{4,18,20,31,47},{6,30,35,36,39},{2,6,8,18,33},{2,9,11,18,34},{7,36,37,20,24},{7,36,41,30,32},{8,27,29,38,42},{5,27,29,15,20},{8,24,26,32,37},{1,2,5,22,30},{1,3,5,0,11},{5,24,26,12,16},{1,0,5,18,21},{1,0,5,40,47},{6,30,35,12,17},{4,18,23,18,21},{4,18,23,26,30},{3,15,17,11,20},{3,15,17,33,47},{3,15,17,0,10},{4,18,23,6,10},{6,30,35,32,35},{6,33,35,18,27},{3,12,14,34,47},{4,21,23,31,47},{6,30,35,40,47},{2,6,8,34,47},{2,9,11,35,47},{7,36,41,17,19},{2,9,11,10,17},{2,6,8,9,17},{7,36,41,33,47},{7,38,41,25,29},{7,38,41,20,24},{8,27,29,32,37},{8,24,26,43,47},{1,0,1,26,30},{8,27,29,43,47},{5,27,29,8,14},{5,27,29,21,25},{5,24,26,17,25},{1,0,2,6,11}},
 {{1,0,5,0,2},{2,6,8,0,4},{3,12,14,0,8},{4,18,21,0,1},{5,24,26,0,2},{6,30,35,0,7},{7,36,36,0,47},{8,9,11,0,4},{4,18,20,25,33},{5,24,29,17,30},{6,30,35,16,34},{3,12,14,27,40},{1,0,2,28,40},{2,6,8,30,33},{8,9,11,30,33},{4,18,20,40,47},{4,18,20,6,11},{5,27,29,0,4},{5,24,29,43,45},{6,30,35,10,11},{3,15,17,27,40},{6,30,31,39,47},{1,3,5,28,40},{3,12,17,9,14},{1,0,5,7,15},{2,6,8,12,18},{2,6,8,39,43},{8,9,11,39,43},{8,9,11,12,19},{4,18,23,12,16},{4,21,23,40,43},{4,18,23,34,39},{5,24,29,31,42},{4,18,23,2,5},{5,27,29,5,7},{5,24,26,3,16},{5,24,29,46,47},{6,30,35,12,15},{3,15,17,41,47},{1,0,2,41,47},{6,32,35,39,47},{1,0,5,16,27},{3,15,17,0,8},{3,12,14,41,47},{6,30,35,35,38},{3,12,17,15,26},{1,3,5,41,47},{1,0,5,3,6},{6,30,35,8,9},{7,37,41,0,47},{5,27,29,8,16},{8,9,11,44,47},{2,6,8,44,47},{4,22,23,0,1},{4,21,23,44,47},{2,6,8,5,11},{8,9,11,5,11},{4,18,23,17,24},{4,21,23,25,33},{2,6,8,19,29},{8,9,11,20,29},{4,21,23,6,11},{2,6,8,34,38},{8,9,11,34,38}},
 {{1,0,5,0,10},{2,6,11,0,20},{3,12,14,0,18},{4,18,23,0,16},{5,24,29,0,11},{6,30,30,0,17},{7,30,32,25,27},{8,24,26,24,27},{1,0,5,25,28},{4,18,20,26,32},{3,12,14,25,30},{7,30,30,32,47},{6,30,32,18,21},{5,24,26,16,19},{8,24,26,32,35},{1,0,2,17,20},{1,0,2,33,36},{4,18,23,33,36},{4,18,20,20,25},{2,6,11,24,25},{3,15,17,0,19},{3,15,17,25,29},{6,32,35,0,14},{7,32,35,32,34},{7,33,35,25,27},{6,33,35,18,20},{5,27,29,16,19},{8,24,26,28,31},{1,0,2,13,16},{1,0,5,37,38},{5,24,26,12,15},{8,24,29,36,47},{1,0,5,21,24},{1,0,2,29,32},{4,21,23,26,32},{4,18,23,17,19},{4,18,23,37,47},{4,21,23,20,25},{2,6,11,26,47},{2,6,11,21,23},{6,32,35,15,17},{7,32,35,35,47},{3,12,14,19,24},{3,12,14,31,47},{6,33,35,21,24},{7,33,35,28,31},{3,15,17,20,24},{3,15,17,30,47},{6,31,31,0,17},{7,31,31,32,47},{5,27,29,20,23},{6,30,32,22,24},{7,30,32,28,31},{8,27,29,32,35},{5,27,29,12,15},{8,27,29,28,31},{8,27,29,24,27},{1,0,5,11,12},{5,24,26,20,23},{1,0,5,39,47},{1,3,5,17,20},{1,3,5,29,32},{1,3,5,33,36},{1,3,5,13,16}},
 {{1,0,2,0,1},{2,6,8,0,2},{3,12,12,0,3},{4,18,19,0,1},{5,24,29,0,0},{6,0,2,14,17},{7,6,9,9,10},{8,0,2,6,8},{3,15,17,0,1},{6,0,1,22,26},{7,6,7,13,15},{2,6,7,5,8},{4,18,18,2,47},{3,13,13,0,2},{1,0,1,3,5},{7,6,6,16,18},{6,0,5,18,19},{8,3,5,6,9},{6,2,5,22,23},{2,9,11,0,2},{7,6,11,11,11},{3,15,15,3,47},{2,10,11,5,6},{4,22,23,0,0},{4,20,20,2,47},{3,14,14,0,2},{1,3,5,0,2},{7,7,11,16,16},{6,0,3,20,21},{8,0,2,9,10},{1,2,3,3,5},{7,8,8,13,15},{5,24,24,1,47},{3,12,12,4,5},{6,3,5,14,17},{7,10,11,9,10},{6,2,2,24,47},{2,6,8,3,4},{2,9,11,3,3},{6,0,1,27,47},{8,3,5,10,13},{4,20,20,0,1},{3,16,17,3,47},{3,15,17,2,2},{2,8,9,5,8},{7,6,11,12,12},{2,10,11,7,8},{4,19,19,2,47},{4,21,23,2,47},{1,0,2,2,2},{4,22,23,1,1},{3,13,13,3,47},{7,9,11,13,15},{3,14,14,3,47},{4,21,21,0,1},{6,4,5,20,21},{3,12,12,6,47},{7,6,6,19,47},{8,0,2,11,13},{5,25,29,1,47},{1,4,5,3,5},{7,7,11,17,47},{6,3,5,24,47},{2,9,11,4,4}},
 {{1,0,0,0,1},{2,6,8,0,1},{3,-12,-12,24,26},{4,-9,-8,16,20},{5,-15,-14,24,28},{6,-3,-2,8,9},{7,0,2,11,16},{8,2,3,0,1},{7,0,2,22,24},{3,-12,-12,27,28},{4,-9,-9,21,22},{5,-15,-15,29,29},{6,-3,-3,12,13},{8,4,4,0,2},{7,0,5,25,26},{1,1,1,0,2},{7,0,2,17,19},{3,-10,-10,24,24},{2,9,11,0,1},{4,-8,-7,21,21},{3,-12,-10,29,29},{5,-14,-13,29,29},{6,-3,-1,10,10},{6,-2,-2,12,15},{5,-13,-13,24,26},{3,-11,-11,24,24},{4,-7,-7,16,18},{8,2,2,3,10},{7,0,0,27,47},{1,0,0,4,6},{8,5,5,0,2},{7,0,5,20,20},{7,4,5,22,24},{2,9,11,3,47},{7,3,5,11,16},{1,1,1,3,10},{4,-8,-8,22,23},{2,6,8,2,2},{6,-3,-1,11,11},{3,-12,-10,30,31},{4,-9,-9,23,23},{3,-11,-10,27,28},{5,-14,-13,30,31},{4,-7,-7,19,20},{3,-11,-11,25,26},{5,-13,-13,27,28},{5,-15,-15,30,31},{6,-1,-1,12,15},{7,1,5,27,47},{6,-1,-1,8,9},{7,3,3,22,24},{3,-10,-10,25,26},{8,2,3,2,2},{6,-3,-3,14,15},{8,3,3,3,10},{1,0,0,2,3},{1,0,0,7,10},{2,6,8,3,47},{4,-7,-7,22,23},{8,4,4,3,10},{7,3,5,17,19},{2,9,11,2,2},{8,5,5,3,10},{7,0,5,21,21}},
 {{1,0,5,0,1},{2,6,10,0,47},{3,12,14,0,45},{4,18,19,0,42},{5,24,27,0,36},{6,30,30,0,34},{7,36,39,0,29},{8,42,44,0,12},{8,42,44,23,26},{6,30,32,40,44},{5,24,26,40,43},{7,36,37,36,40},{8,42,45,30,32},{4,21,22,0,41},{8,42,43,16,18},{6,30,32,35,39},{6,33,34,40,43},{7,39,41,36,37},{5,24,25,37,39},{5,27,29,40,43},{7,36,41,30,32},{3,15,16,0,44},{4,21,23,42,44},{8,42,47,33,34},{8,42,44,19,22},{6,32,32,0,34},{8,45,47,23,26},{6,30,31,45,47},{8,45,46,0,15},{6,33,35,35,36},{4,18,20,43,44},{6,33,33,44,47},{7,36,38,41,47},{5,26,29,37,39},{5,27,29,44,47},{3,17,17,0,47},{5,24,26,44,47},{5,28,29,0,36},{7,36,41,33,35},{7,40,41,0,29},{7,39,41,38,47},{3,12,14,46,47},{4,23,23,0,41},{8,45,47,19,22},{8,42,47,35,47},{6,33,35,0,34},{4,21,23,45,47},{8,46,47,30,32},{8,44,47,16,18},{6,32,32,45,47},{1,0,5,2,47},{8,47,47,0,15},{6,31,31,0,34},{8,42,44,27,29},{6,33,35,37,39},{8,45,47,27,29},{7,38,38,36,40},{4,18,20,45,47},{6,35,35,40,43},{8,42,44,13,15},{2,11,11,0,47},{4,20,20,0,42},{6,34,35,44,47},{3,15,16,45,47}},
 {{1,42,42,17,18},{2,42,44,30,32},{3,42,45,9,10},{4,42,44,23,25},{5,42,43,13,14},{6,42,47,33,33},{7,36,38,0,32},{8,42,44,0,0},{8,46,46,0,0},{7,36,36,36,47},{5,42,43,15,15},{1,44,44,17,22},{8,46,47,2,2},{6,42,42,35,35},{4,45,47,23,24},{3,42,44,11,12},{2,46,46,30,31},{8,45,45,0,0},{7,38,41,36,37},{7,39,41,0,33},{5,44,47,15,15},{6,43,43,35,47},{5,45,47,13,13},{1,46,46,17,22},{8,46,46,1,1},{8,46,46,7,8},{4,45,46,27,29},{1,42,43,19,19},{6,42,43,34,34},{3,46,47,11,11},{8,42,44,1,1},{4,42,44,26,27},{3,47,47,9,10},{2,47,47,30,32},{2,45,45,30,32},{7,38,38,38,47},{7,37,37,36,47},{7,36,38,33,35},{5,44,47,16,16},{8,45,45,1,8},{8,42,44,2,8},{1,43,43,17,18},{6,44,47,34,34},{1,45,45,17,22},{1,47,47,17,22},{8,47,47,1,1},{4,47,47,27,29},{5,45,47,14,14},{4,45,47,25,26},{4,42,44,28,29},{7,39,41,34,35},{8,46,47,3,6},{5,42,43,16,16},{2,46,46,32,32},{5,44,44,13,14},{6,44,47,35,47},{3,45,45,11,12},{3,46,46,9,10},{8,47,47,0,0},{8,47,47,7,8},{6,42,42,36,47},{1,42,43,20,22},{3,46,47,12,12},{7,39,41,38,47}},
 {{1,0,3,0,43},{2,6,8,0,6},{3,12,14,0,7},{4,18,20,0,10},{5,24,26,0,10},{6,30,32,0,6},{7,36,41,0,4},{8,42,45,0,2},{4,21,23,0,10},{5,24,26,30,35},{3,12,14,32,40},{6,33,35,0,6},{2,6,8,37,41},{7,36,41,39,40},{8,42,43,43,47},{4,21,23,27,33},{4,18,20,28,38},{5,24,29,11,19},{5,27,29,30,39},{3,12,16,8,31},{3,15,17,32,39},{6,30,32,35,40},{2,6,11,7,8},{6,33,35,36,41},{1,0,1,44,47},{2,6,8,42,47},{7,36,38,43,47},{8,45,45,43,47},{7,36,41,8,38},{4,21,23,39,42},{4,18,20,39,42},{4,21,23,11,26},{4,18,20,11,18},{5,24,29,20,24},{5,24,26,40,47},{5,27,29,0,10},{8,42,47,3,42},{5,27,29,40,47},{3,15,17,0,7},{3,15,17,40,47},{3,12,14,41,47},{3,17,17,8,31},{2,9,11,0,6},{6,30,32,7,34},{6,30,32,41,47},{1,4,5,0,43},{6,33,35,42,47},{6,33,35,7,35},{2,9,11,37,41},{2,9,11,42,47},{1,2,5,44,47},{2,6,11,9,36},{7,39,41,43,47},{7,36,41,41,42},{8,44,44,43,47},{8,46,47,43,47},{7,36,41,5,7},{8,46,47,0,2},{4,18,20,43,47},{4,18,20,19,27},{5,24,26,36,39},{5,24,29,25,29},{4,21,23,43,47},{4,21,23,34,38}},
 {{1,0,1,0,2},{2,6,8,0,6},{3,12,14,0,8},{4,18,23,0,5},{5,24,29,0,8},{6,30,32,0,7},{7,36,39,0,5},{8,42,45,0,2},{3,12,16,16,35},{4,18,23,19,22},{7,36,37,8,35},{2,9,11,0,7},{5,24,29,21,24},{6,33,35,0,7},{1,0,4,5,41},{3,15,15,0,15},{3,17,17,16,27},{7,38,41,8,40},{4,18,18,27,47},{2,9,11,10,37},{4,18,23,11,14},{7,36,41,6,6},{2,6,8,9,39},{5,24,27,29,47},{5,24,29,13,16},{6,30,32,10,34},{6,33,35,10,36},{8,42,47,3,5},{1,0,5,42,44},{1,0,5,3,3},{3,17,17,0,10},{2,9,11,8,8},{3,17,17,28,47},{3,12,16,36,47},{4,19,23,27,47},{7,38,41,41,47},{4,18,23,6,10},{7,36,37,36,47},{3,12,14,9,15},{6,30,32,35,47},{4,18,23,15,18},{4,18,23,23,26},{6,33,35,8,8},{2,6,8,7,8},{7,40,41,0,5},{5,24,29,25,28},{5,24,29,9,12},{2,9,11,38,47},{7,36,41,7,7},{5,28,29,29,47},{2,6,8,40,47},{5,24,29,17,20},{8,42,47,6,47},{6,33,35,37,47},{1,2,5,0,2},{6,30,32,8,9},{1,5,5,5,41},{1,0,5,45,47},{1,0,5,4,4},{8,46,47,0,2},{6,33,35,9,9},{2,9,11,9,9},{3,16,16,0,15},{3,17,17,11,15}},
 {{1,21,23,0,2},{2,6,8,0,2},{3,12,14,0,3},{4,18,20,0,1},{5,24,26,0,4},{6,30,32,0,3},{7,36,37,0,47},{8,27,29,0,4},{1,21,23,12,32},{8,27,27,12,29},{5,24,26,13,22},{4,18,20,11,15},{3,15,17,0,4},{6,33,35,0,3},{1,21,21,9,10},{8,27,27,30,35},{5,24,26,10,10},{4,18,20,36,40},{4,18,20,7,9},{1,21,23,36,40},{5,24,24,33,35},{8,27,29,10,10},{3,15,17,9,41},{3,12,14,8,41},{6,30,32,8,42},{6,33,35,7,43},{1,21,23,11,11},{2,9,11,0,3},{1,21,23,5,6},{5,24,24,11,12},{4,18,20,10,10},{8,27,29,36,47},{4,18,20,16,35},{8,28,29,12,17},{8,27,29,5,7},{5,24,26,23,32},{1,21,22,33,35},{5,24,26,5,9},{1,21,23,41,47},{4,18,20,41,47},{5,24,26,36,47},{4,18,20,4,6},{8,27,29,11,11},{3,15,17,5,8},{3,15,17,42,47},{3,12,14,42,47},{1,22,23,9,10},{3,12,14,4,7},{6,30,32,4,7},{6,33,35,4,6},{6,30,32,43,47},{2,9,11,4,47},{8,28,29,30,35},{5,25,26,11,12},{1,21,23,3,4},{7,38,41,0,47},{6,33,35,44,47},{1,21,23,7,8},{2,6,8,3,47},{5,25,26,33,35},{8,27,29,8,9},{1,23,23,33,35},{8,28,29,18,29},{4,18,20,2,3}},
 {{1,27,27,48,50},{2,21,21,48,50},{3,18,18,48,50},{4,18,23,0,47},{5,24,26,0,0},{6,24,24,48,50},{7,27,27,0,2},{8,24,26,9,9},{7,27,29,9,9},{1,27,28,53,53},{2,21,21,51,51},{3,18,18,52,52},{6,24,24,52,55},{7,27,29,5,6},{8,24,26,41,41},{6,24,24,51,51},{2,21,23,52,53},{1,28,29,48,50},{5,24,26,5,6},{7,27,28,42,44},{3,18,18,51,51},{1,29,29,53,53},{3,18,18,53,55},{2,22,22,48,50},{6,26,26,52,52},{8,24,26,44,45},{7,27,29,7,7},{1,28,28,51,52},{2,22,22,51,51},{6,25,25,51,51},{7,27,29,3,4},{7,27,29,45,47},{3,20,20,51,51},{5,24,26,3,4},{2,23,23,48,50},{6,25,25,48,50},{2,21,23,54,55},{5,24,26,7,7},{8,24,26,10,15},{1,27,27,52,52},{7,27,29,10,41},{3,19,20,52,52},{1,29,29,54,55},{1,27,28,54,55},{2,23,23,51,51},{6,26,26,51,51},{3,19,19,48,50},{3,19,19,53,55},{3,19,19,51,51},{6,25,25,52,55},{5,24,26,1,2},{7,27,29,8,8},{8,24,26,42,43},{6,26,26,53,55},{1,29,29,51,52},{8,24,26,16,40},{8,24,26,46,47},{1,27,27,51,51},{7,28,29,0,2},{7,29,29,42,44},{5,24,26,8,8},{3,20,20,48,50},{3,20,20,53,55},{6,26,26,48,50}},
 {{1,0,0,0,12},{2,6,6,0,24},{3,12,13,0,33},{4,18,20,0,37},{5,24,24,0,42},{6,30,32,0,45},{7,36,41,0,47},{8,42,47,0,0},{1,0,2,23,27},{2,6,11,33,34},{3,12,14,39,41},{4,18,20,41,44},{1,0,1,32,34},{2,6,7,27,32},{1,2,5,0,16},{2,6,11,40,40},{3,12,15,34,35},{3,12,13,45,47},{8,42,47,2,45},{5,27,29,0,43},{4,21,21,0,40},{2,10,11,27,28},{4,21,23,41,44},{1,3,5,23,26},{1,0,3,35,47},{1,1,1,0,13},{6,33,35,0,46},{1,2,5,19,20},{2,6,10,42,47},{2,6,7,37,39},{3,12,14,36,38},{3,15,17,39,44},{2,6,11,25,26},{5,24,26,43,47},{3,14,17,0,33},{8,42,47,46,47},{8,42,47,1,1},{3,14,17,45,47},{5,27,29,44,47},{4,18,20,38,40},{2,8,9,27,32},{1,4,5,35,47},{1,0,2,28,31},{1,0,0,13,22},{4,21,23,45,47},{4,18,20,45,47},{6,30,32,46,47},{4,22,23,0,40},{2,11,11,42,47},{1,1,1,14,22},{1,3,5,27,31},{1,2,5,21,22},{3,16,17,34,35},{2,6,11,35,36},{1,2,5,32,34},{2,10,11,29,32},{3,12,14,42,44},{2,8,11,37,39},{2,7,11,0,24},{5,25,26,0,42},{1,2,5,17,18},{3,15,17,36,38},{2,6,11,41,41},{6,33,35,47,47}},
 {{1,0,0,0,10},{2,6,8,0,36},{3,-15,-13,0,0},{4,-9,-9,16,17},{5,-12,-12,8,10},{6,-6,-4,0,0},{7,0,2,25,28},{8,0,2,17,20},{3,-15,-15,4,4},{4,-9,-9,20,20},{5,-12,-12,13,13},{7,3,5,25,29},{3,-15,-15,6,6},{6,-6,-5,3,4},{3,-15,-15,3,3},{5,-11,-11,8,12},{4,-7,-7,20,21},{4,-8,-8,16,18},{5,-12,-12,14,14},{3,-15,-15,5,5},{7,3,5,35,36},{2,9,11,0,38},{1,0,5,11,14},{8,0,2,21,24},{6,-6,-5,5,7},{3,-15,-15,2,2},{7,0,1,33,47},{3,-15,-15,7,7},{5,-12,-11,15,15},{6,-6,-4,2,2},{5,-10,-10,8,12},{4,-9,-8,21,23},{5,-12,-12,11,11},{4,-7,-7,16,19},{3,-14,-14,3,3},{4,-9,-9,18,18},{4,-7,-7,22,23},{3,-15,-13,1,1},{2,9,11,39,47},{3,-14,-13,5,5},{7,3,5,30,34},{8,3,5,17,20},{7,3,5,37,47},{3,-14,-13,4,4},{6,-4,-4,5,7},{1,1,5,0,10},{1,0,5,15,16},{7,0,2,29,32},{2,6,8,37,47},{8,3,5,21,24},{6,-4,-4,3,4},{6,-6,-4,1,1},{7,2,2,33,47},{3,-14,-13,6,6},{3,-14,-13,7,7},{5,-11,-10,13,13},{5,-11,-10,14,14},{4,-8,-8,19,19},{3,-14,-13,2,2},{3,-13,-13,3,3},{5,-10,-10,15,15},{4,-8,-8,20,20},{5,-12,-12,12,12},{4,-9,-9,19,19}},
 {{1,36,41,11,12},{2,42,44,15,16},{3,34,34,0,9},{4,18,21,0,0},{5,24,24,0,1},{6,30,33,0,1},{7,36,38,0,1},{8,42,45,0,4},{2,42,47,23,23},{7,36,38,4,5},{5,27,29,0,0},{8,42,45,9,11},{2,42,44,27,47},{7,36,38,6,10},{7,39,41,0,1},{6,30,31,3,3},{2,42,44,19,20},{4,22,22,0,47},{5,27,28,3,47},{5,24,25,2,47},{8,42,44,12,14},{1,36,41,16,17},{8,46,47,0,1},{6,30,31,4,47},{7,40,40,6,10},{2,46,46,27,47},{2,42,47,25,25},{7,39,41,2,2},{3,34,35,10,10},{4,18,20,1,47},{5,27,27,2,2},{2,45,47,15,18},{2,45,47,19,22},{4,23,23,0,1},{7,36,38,3,3},{7,39,41,4,5},{5,26,26,2,47},{8,46,47,9,11},{1,36,41,13,15},{8,45,47,12,14},{5,25,26,0,1},{6,30,33,2,2},{8,42,45,5,8},{8,46,47,2,8},{5,29,29,3,47},{1,36,41,18,47},{7,39,41,3,3},{6,32,33,4,47},{2,47,47,27,47},{6,32,33,3,3},{7,39,39,6,10},{4,21,21,1,47},{2,42,47,24,24},{7,36,38,2,2},{2,42,47,26,26},{5,28,29,2,2},{3,35,35,0,9},{7,41,41,6,10},{3,34,35,11,47},{2,42,44,17,18},{2,42,44,21,22},{4,23,23,2,47},{5,27,29,1,1},{2,45,45,27,47}},
 {{1,42,43,11,13},{2,42,44,4,4},{3,42,43,25,25},{4,45,45,0,0},{5,42,43,19,21},{6,42,45,8,8},{7,36,37,0,47},{8,42,42,0,1},{3,42,44,28,28},{4,46,46,0,0},{1,42,44,14,15},{8,44,44,0,0},{2,42,45,6,6},{3,42,45,30,47},{5,44,44,19,24},{6,42,46,9,9},{3,44,44,25,26},{4,47,47,0,0},{1,45,47,14,15},{3,47,47,30,31},{8,43,43,0,1},{6,42,46,10,10},{5,42,42,23,24},{2,42,44,5,5},{2,42,45,7,7},{1,46,47,11,11},{4,45,45,2,2},{8,44,44,2,2},{5,46,46,19,24},{3,44,44,27,27},{3,42,45,29,29},{7,38,41,0,47},{3,42,43,26,27},{4,46,46,2,3},{6,46,47,8,8},{4,47,47,1,3},{8,43,43,2,2},{5,43,43,23,24},{1,42,44,16,18},{1,45,47,16,18},{3,47,47,32,47},{2,45,47,4,4},{3,46,46,30,47},{1,46,47,12,13},{6,47,47,9,9},{6,47,47,10,10},{4,45,45,3,3},{8,44,44,3,3},{2,46,47,6,6},{2,46,47,7,7},{8,42,42,2,3},{1,44,45,11,13},{5,45,45,19,24},{3,45,47,25,26},{5,47,47,19,24},{5,42,43,22,22},{3,45,47,28,28},{2,45,47,5,5},{3,45,47,27,27},{4,45,45,1,1},{8,44,44,1,1},{3,46,47,29,29},{4,46,46,1,1},{8,43,43,3,3}},
 {{1,42,43,14,16},{2,39,39,0,2},{3,12,16,0,47},{4,18,19,0,2},{5,24,26,0,1},{6,30,32,0,1},{7,36,38,0,0},{8,42,45,0,3},{6,30,31,7,9},{8,42,44,7,8},{1,42,47,20,21},{5,27,29,0,2},{2,39,41,7,8},{7,36,38,7,9},{4,18,20,3,47},{6,30,33,10,47},{6,33,35,0,2},{8,45,47,7,9},{1,42,44,17,19},{1,42,47,24,25},{8,42,44,4,6},{5,27,29,6,7},{5,24,24,5,47},{2,39,40,12,47},{7,36,37,12,47},{2,39,41,3,4},{7,36,38,2,3},{4,22,23,3,4},{6,32,33,7,9},{4,20,21,0,2},{6,33,35,3,4},{6,30,32,4,6},{8,46,47,0,3},{1,42,47,22,23},{8,42,44,11,13},{6,34,35,10,47},{1,45,47,14,16},{8,45,47,10,11},{5,27,29,8,47},{1,45,47,17,19},{5,26,26,5,47},{1,42,47,26,47},{5,27,29,3,5},{7,36,38,10,11},{2,40,41,0,2},{8,45,47,4,6},{2,41,41,12,47},{3,17,17,0,47},{5,24,26,2,4},{7,36,38,4,6},{2,39,41,9,11},{4,22,23,5,47},{4,22,23,0,2},{6,34,35,7,9},{7,36,38,1,1},{4,21,21,3,47},{5,25,25,5,47},{7,38,38,12,47},{6,30,32,2,3},{6,33,35,5,6},{1,44,44,14,16},{2,39,41,5,6},{8,42,44,9,10},{8,45,47,12,13}},
 {{1,60,62,8,8},{2,51,53,8,8},{3,51,53,16,16},{4,54,56,16,17},{5,42,43,14,14},{6,42,47,6,6},{7,42,45,21,21},{8,42,47,0,0},{5,42,44,17,17},{8,42,44,3,3},{6,42,47,10,10},{1,60,62,12,12},{7,42,47,24,24},{2,51,53,12,12},{3,51,53,20,21},{4,54,56,20,20},{5,45,45,17,19},{8,42,44,2,2},{6,42,43,12,13},{8,42,47,4,4},{7,42,46,26,26},{5,44,44,14,14},{1,60,62,10,10},{1,60,62,14,14},{6,42,47,8,8},{7,46,47,21,22},{2,51,53,10,10},{2,51,53,14,14},{4,54,56,22,22},{3,51,53,18,18},{5,45,47,14,16},{3,51,53,22,23},{6,44,47,12,13},{4,54,56,18,19},{5,46,47,17,20},{8,45,47,3,3},{7,47,47,26,47},{5,42,44,18,18},{8,45,47,2,2},{8,42,47,1,1},{1,60,62,9,9},{1,60,62,13,13},{8,42,47,5,5},{7,42,47,25,25},{6,42,47,11,11},{6,42,47,9,9},{7,42,45,22,23},{6,42,47,7,7},{1,60,62,11,11},{1,60,62,15,15},{7,46,47,23,23},{5,42,43,15,16},{2,51,53,11,11},{2,51,53,15,15},{4,54,56,21,21},{2,51,53,13,13},{2,51,53,9,9},{3,51,53,17,17},{4,54,56,23,23},{5,44,44,15,16},{5,45,45,20,20},{3,51,53,19,19},{5,42,44,19,20},{7,42,46,27,47}},
 {{1,0,0,0,17},{2,6,8,0,9},{3,12,15,0,10},{4,18,20,0,19},{5,24,26,0,20},{6,30,35,0,6},{7,36,38,0,10},{8,42,44,0,7},{6,30,32,19,30},{7,39,41,0,10},{8,42,47,16,19},{3,12,14,21,31},{2,6,8,24,30},{5,27,29,0,19},{1,0,1,18,26},{4,21,23,0,19},{7,39,41,19,26},{6,30,35,11,14},{6,30,35,31,35},{8,42,47,24,27},{7,36,38,22,29},{8,45,47,0,6},{3,12,17,32,36},{2,6,11,31,34},{3,12,17,11,17},{2,6,11,10,15},{5,27,29,27,34},{5,24,26,28,34},{1,0,5,27,29},{1,2,5,0,4},{4,21,23,25,33},{4,18,20,26,33},{7,39,41,27,47},{8,42,47,28,47},{6,30,35,7,10},{7,39,41,11,18},{6,33,35,19,30},{6,30,35,15,18},{6,30,35,36,47},{7,36,38,30,47},{8,45,47,7,15},{8,42,47,20,23},{7,36,38,11,21},{8,42,44,8,15},{3,15,17,21,31},{2,6,11,35,47},{3,16,17,0,10},{3,12,17,37,47},{2,9,11,24,30},{3,12,17,18,20},{2,9,11,0,9},{2,6,11,16,23},{1,0,5,30,47},{5,27,29,35,47},{1,2,5,5,17},{5,27,29,20,26},{5,24,26,21,27},{5,24,26,35,47},{4,21,23,34,47},{4,18,20,20,25},{4,21,23,20,24},{4,18,20,34,47},{1,2,5,18,26},{1,1,1,0,17}},
 {{1,0,1,0,12},{2,6,8,0,9},{3,12,14,0,15},{4,18,20,0,15},{5,24,29,0,4},{6,30,35,0,5},{7,36,41,0,4},{8,42,47,0,2},{6,30,32,24,34},{4,21,23,0,17},{7,36,38,24,34},{2,6,11,25,31},{5,24,26,27,37},{3,12,14,29,36},{8,42,44,23,29},{1,0,2,26,28},{6,30,35,12,17},{6,33,35,24,33},{4,21,23,32,38},{4,18,20,30,37},{7,39,41,24,32},{2,6,11,10,15},{2,6,11,35,36},{7,36,41,10,15},{5,24,29,14,21},{3,15,17,29,36},{5,24,26,38,47},{3,12,17,16,23},{8,45,47,23,25},{1,3,5,26,31},{8,42,47,9,17},{1,0,5,13,20},{6,30,35,6,11},{6,30,35,18,23},{6,30,32,35,47},{6,33,35,34,47},{4,21,23,18,31},{7,36,38,35,47},{4,21,23,39,47},{4,18,20,16,29},{4,18,20,38,47},{2,6,11,37,47},{2,6,11,16,24},{2,9,11,0,9},{3,12,14,37,47},{7,36,41,5,9},{5,27,29,27,37},{5,24,29,22,26},{5,24,29,5,13},{7,36,41,16,23},{2,6,11,32,34},{3,12,17,24,28},{7,39,41,33,47},{3,15,17,37,47},{3,15,17,0,15},{5,27,29,38,47},{8,42,44,30,47},{8,45,47,26,47},{1,3,5,32,47},{8,42,47,18,22},{1,0,2,29,47},{8,42,47,3,8},{1,0,5,21,25},{1,2,5,0,12}},
 {{1,0,4,0,11},{2,6,11,0,12},{3,12,15,0,6},{4,18,20,0,7},{5,24,29,0,7},{6,18,20,14,15},{7,36,36,0,47},{8,42,42,0,6},{3,12,17,13,13},{5,24,24,13,15},{8,42,42,11,15},{4,18,19,11,13},{3,12,15,17,18},{6,18,20,18,20},{3,12,17,9,9},{1,5,5,0,8},{5,24,26,16,17},{5,24,24,10,12},{8,42,47,7,8},{8,43,43,11,47},{3,16,16,17,47},{4,21,23,0,7},{6,18,21,21,47},{4,22,22,11,13},{3,12,15,7,8},{3,12,17,11,11},{3,12,17,15,15},{6,18,20,16,17},{1,5,5,12,14},{1,0,3,12,47},{5,24,26,8,9},{5,24,29,18,47},{8,42,43,9,10},{5,27,29,13,15},{5,27,29,10,12},{8,42,42,16,47},{8,43,47,0,6},{4,21,23,8,10},{7,37,41,0,47},{8,44,47,11,47},{3,12,15,19,47},{3,17,17,17,47},{6,22,23,21,47},{4,23,23,11,13},{6,21,23,18,20},{4,18,20,8,10},{3,16,17,7,8},{3,16,17,0,6},{4,20,21,11,13},{6,21,23,14,15},{3,12,17,16,16},{3,12,17,10,10},{3,12,17,12,12},{2,6,11,13,47},{3,12,17,14,14},{1,4,4,12,47},{1,5,5,9,11},{6,21,23,16,17},{5,27,29,16,17},{5,27,29,8,9},{8,44,47,9,10},{1,5,5,15,47},{5,25,26,13,15},{5,25,26,10,12}},
 {{1,0,1,0,2},{2,6,8,0,0},{3,12,14,0,1},{4,18,20,0,1},{5,24,27,0,1},{6,30,35,0,47},{7,0,2,12,13},{8,6,8,7,9},{7,0,0,17,21},{3,12,15,7,8},{1,0,5,5,6},{4,18,18,5,47},{8,9,11,7,8},{2,9,11,0,0},{5,24,26,2,2},{3,15,17,0,2},{7,1,5,17,18},{7,3,5,12,13},{1,2,2,0,4},{3,12,12,9,47},{1,0,1,9,11},{4,21,23,0,2},{4,20,23,5,5},{2,6,8,2,3},{8,6,8,12,12},{8,9,9,11,47},{7,0,2,15,15},{2,9,11,3,4},{5,24,24,3,47},{1,4,4,0,4},{3,12,14,4,6},{1,0,5,7,7},{3,14,17,9,47},{7,1,5,19,20},{7,0,0,22,47},{3,15,17,3,4},{4,20,23,6,47},{5,28,29,0,1},{3,16,17,7,8},{4,21,23,3,4},{1,0,1,3,4},{7,3,5,14,16},{2,6,8,4,6},{8,6,8,10,11},{1,2,5,9,11},{2,6,8,1,1},{8,6,8,13,47},{4,18,20,2,4},{8,9,11,9,10},{4,19,19,5,47},{7,0,2,14,14},{3,12,14,2,3},{7,0,2,16,16},{1,5,5,0,4},{8,10,11,11,47},{5,25,29,3,47},{2,9,11,1,2},{2,9,11,5,6},{3,15,17,5,6},{7,1,5,21,47},{5,27,29,2,2},{1,0,5,8,8},{3,13,13,9,47},{1,3,3,0,4}},
 {{1,0,0,0,2},{2,0,0,12,12},{3,0,0,17,17},{4,0,0,7,7},{5,0,0,14,15},{6,2,2,7,8},{7,0,0,20,20},{8,0,0,5,5},{4,1,1,7,7},{5,2,2,14,14},{2,0,0,13,13},{7,0,5,22,22},{6,3,3,7,8},{1,2,2,0,4},{3,1,1,17,17},{8,0,0,6,6},{5,1,1,14,14},{4,1,1,10,10},{6,4,4,7,11},{1,1,1,0,3},{7,0,5,24,24},{2,2,2,12,12},{2,2,2,13,13},{7,1,5,20,20},{4,0,0,9,9},{3,1,5,18,18},{5,2,5,15,15},{8,1,1,6,6},{6,2,2,10,10},{5,1,1,15,15},{1,4,4,0,4},{3,0,0,19,19},{8,1,1,5,5},{1,0,0,3,3},{4,1,1,9,9},{6,5,5,7,11},{4,1,1,11,11},{2,3,5,12,12},{2,3,5,13,13},{6,3,3,9,11},{5,1,1,16,16},{3,1,5,19,19},{7,0,0,21,21},{7,0,5,23,23},{7,0,5,25,47},{5,0,0,16,16},{4,0,0,10,11},{5,2,5,16,16},{3,2,5,17,17},{7,1,5,21,21},{2,1,1,12,12},{2,1,1,13,13},{8,2,5,6,6},{8,2,5,5,5},{4,0,0,8,8},{6,2,2,9,9},{5,3,5,14,14},{1,3,3,0,4},{1,1,1,4,4},{1,0,0,4,4},{4,1,1,8,8},{3,0,0,18,18},{1,5,5,0,4},{6,2,2,11,11}},
}

local rect64Parents={}
for j,items in ipairs(G.rect64)do
 local by={};for i,a in ipairs(items)do if a then local list=by[a[1]]or{};list[#list+1]=i;by[a[1]]=list end end
 rect64Parents[j]=by
end
local oldArea,oldOwner=G.areaFor,G.ownerFor
function G.areaFor(origin,job,i,balanceFrom,expandFrom,fleetSize,expand64From)
 if not expand64From or job<expand64From then return oldArea(origin,job,i,balanceFrom,expandFrom,fleetSize==64 and 25 or fleetSize)end
 local a=G.rect64[job][i];if not a then return nil end
 local r=G.region(origin,job);return r.x+a[2],r.x+a[3],r.z+a[4],r.z+a[5]
end
function G.ownerFor(origin,job,parent,x,z,balanceFrom,expandFrom,fleetSize,expand64From)
 if not expand64From or job<expand64From then return oldOwner(origin,job,parent,x,z,balanceFrom,expandFrom,fleetSize==64 and 25 or fleetSize)end
 local r=G.region(origin,job);local px,pz=x-r.x,z-r.z
 for _,i in ipairs(rect64Parents[job][parent]or{})do local a=G.rect64[job][i]
  if px>=a[2]and px<=a[3]and pz>=a[4]and pz<=a[5]then return i end
 end
 error("Unassigned coordinate in 64-worker plan")
end

G.legacyJobs=#G.jobs
local oldRegion,oldBounds=G.region,G.bounds
function G.region(origin,job)
 local j=G.jobs[job]
 if j and j.full then return{x=origin.x-origin.x%16+j.cx*16,z=origin.z-origin.z%16+j.cz*16}end
 return oldRegion(origin,job)
end
function G.bounds(origin,job,balanceFrom)
 local j=G.jobs[job]
 if j and j.full then local r=G.region(origin,job);local x,z=r.x/16,r.z/16;return x,z,x+4,z+4,25 end
 return oldBounds(origin,job,balanceFrom)
end
function G.appendFull(cx,cz,rects)
 assert(cx>=0 and cx<=10 and cz>=0 and cz<=10)
 local j=#G.jobs+1;G.jobs[j]={full=true,cx=cx,cz=cz,wave=1,counts={}}
 G.rect64[j]=rects
end
local fullLayouts={
 "0000402d2e4244292b464a2c2e45472c2e484a26264f4f27294b4d27294e4f2a2b4b4f2c2e4b4f31333c3e30333f402f304144313341442f3345472f33484a2f314b4f32334b4f34343b443434454f35353a443535454e3637383a36373b403637414936374a4a36374b4c3838373f383840493939363e39393f483a3a353d3a3a3e473b3b343c3b3b3d4641432e2f44462c2f47482b2f49492a2f4a4d282a4e4f272a4a4c2b2f4d4f2b2f3d403032414430323c3e33343f44333445483034494a30344b4d30344e4f30343c3e35383f4135383c3e393d3f41393d3c3f3e4040413e403c3f4144424635384246393b42453c3e474935374749383a4a4c35384d4f3536",
 "0500400b10131c11130f1c14180b121418131c000a1f270b0d1d270e121d2713181d27191c0a161d1f0916191f171f191f20272026080c20260d132026141c20261d27000d282b000d2c2f0e19282b0e192c2f001330320013333a1416303c1719303e1a212830222628301a1f3139202631391a1f3a4020213a4f22263a422226434f272d080d2e34090d27340e1127341215272d161e2e34161e272e1f272f341f2735380b1639400f16353c171d3d42171d353d1e233e451e2335412427424e24272731282c27312d32323b282d323b2e323c41282e3c412f3242482832494f2832272e3339272e3a3e272e3f47272c484f2f3233403336333e373a333c3b4f3339",
 "0a00400002282900022a2c03042a2c00042d3005092b2d05082e30090a2e300b0d2f30000131350204313505073135080a31350b0b31350c0e31350f10323511123335000436370304383804043939050536390607363b0809363a0a0c363a080c3b3c090c3d3f0d0f363a0d0f3b3e1012363910123a3e0d0e3f410f123f410f12424311124446131535381315393c13153d411616383b1719393b16193c3d16193e4113144248151642481516494b171942461719474a17174b4c18194b4f1a1b3c401c1d3e401a1e41431a1e44441a1e45471a1e484a1a1b4b4f1c1e4b4f1f2042441f2145471f21484a2224464a1f214b4f22234b4f24264b4d24264e4f27274f4f",
 "0a0540161c0014131c1518101c191d0f1c1e2100072328080f222810142228151c22281d2700061d27070d1d210e1322270e131d21141d2227141d1d271e241d2725282830010c28320d0f283210142832151a33370d1538400f15333c161a3d44161a282f1b2130381b2139401b2141461b2128322228333b22283c422228434722280016292b00162c2d00162e2f0f163035171e292d171e2e351f27292d1f272e351117363c181f363c161f3d401b1f414f2023364124273641202742472027484f2832292f333b292f3c42292f4347292f282f30363038303639463033394534362832373b28323c41283242442830454f333c373b3d44373b33403c3e333c3f44",
 "0505400508161c04081d210008222400082528090a13190b0d0f19090d1a280e120b110e1212170e12182813140a17131418281516091215161328171a070a1b20050a212600072126080a171d0b131e260b0e1e260f13171e1417171e181d1f2614181f26191d171d1e281e261e280008292c00082d2f0408303b090d2937090d38420e122931131629310e16323a0e113b4012163b400e12414613164148171e2933171e3438171e393d171e3e45171e464b1f2229341f22353d232629342326353d1f263e471f26484a1f264b4f272900082a2e0008272a09112b2e0911272a121b272a1c282b2e1228272e292f272e3035272a363d2b2e363d272e3e42272e4347",
 "050528272e484a272e4b4f2f36060b2f360c122f32131d3336131d2f361e282f3629332f36343c2f333d4534363d452f32464b3336464a373a09103b3f0b10373b11163c3f1116373f171f373a20283b3f202840420f194347131940481a1c40491d1f40462028474f2024474f2528373a29393b3f2939373c3a403d3f3a40373a41483b3f414640462931474f292b474f2c3140493234404835374047383b40443c42",
 "000540111a0d120d1a13150910161a111a161a1d25010c1b250d0f1b2510151b25161a070c1b220d141b22151d1b221e251b220608232809102328111923281a252328060a292f0b11292f121a292f1b25292f0714303208143336151d30361e2530360910373b111a373b0d1a3c3e111a3f441b25373c1b253d411b2542441d25454f2629000e2a2d000e262d0f13262d141a2e31000f2e31101a32380016323c171a262e1b212f371b212637222426372527383e1b20384f2123384f2424384f2527262e282d262e2e342f37282e2f372f34383b28343c3e28343f4f282c3f4f2d2e262c353d2d32353d333c3538333a393d262d3e422e363e42262f434926324a4f",
 "000a402528000126280205292d0002292d0305282906082a2d06082a2d090b2c2d0c0e2e300004313200042e3205072e32080a2e300b0e2e300f1231320b103132111433350003333504063335070d3637050636370707363a080a363a0b0d33360e113336121437380e14393a0e143337151635371719383a1518383a191c3b3b0b103c3d0d103e3e0f103b3c11173d3e11173f4010113f4112133f411417424413173b3e181b3b3e1c1d3f41181d4244181d3c3e1e1f3f411e204041212242441e214244222445461518474917184548191a494c191a454a1b1e4b4f1b1c4b4f1d1e45471f2345472426484a1f24484a25274b4f1f224b4f23254b4d26294e4f262a",
 "050a4000051d29060c20290d1119200d1121291216151c171a131c121a1d22121a232921260007212608101b201116212611161b20171f2126171f1b21202922262029272900172a2b00172c2d00172e331117272d18202e331820272b21292c332129343a1319343a1a213b3f1821404f1c21343a22293b40222941472229484f2229000a2a320b0d2a340e132a3414182a340b10353e111335421418353e14183f46191f2a3320262a33191f343c2026343c191f3d4320263d431920444821264449272d2a34272d353d272d3e44272d45492e342a312e34323a2e303b4831343b47353a2a343b3f2a3440422a34434e2a323539353e35393f463a4235393a403a42",
 "0a0a40181a0003171a040515160608171a060811130a0d1416090d171a090d0d0e10110b0e12130f110e0f0f11101312160e101216111317180e13191a0e131b1f00011b1c02061d1f02061b1f070a1b1c0b101b1c11131d1f0b0e1d1f0f122024000220240305252800012527020520220608232506082023090b20210c0e09111414121b141408111515121a15150710161611191616060f1717101817170304181905051819060e18190f1418191517181900031a1b040a1a1b0b111a1b12151a1b00041c1c00041d2005071c20080a1c200b0b1c200c0e1c200f101c1f11131c1e00042124000225270304252700022829050a2121050a2223050924260b0d2122",
 "000040373936383639393933343b3c35363a3c37393a3c31333d3e34393d3e30313f4032393f402d2e42442b2e45462f3141432f3144463233414634354146363741463839414626274d4f292a484a282a4b4c282a4d4f2b2f47492b2f4a4c2b2f4d4f3032474a3335474a363647493739474936374a4a30324b4f33354b4d33354e4f36374b4c404130303c3e32333b3e34343f4131343a3c35363a3c37393d3f3539404135393a3d3a3c3a3d3d3f3e413a3d3e413e3f3a3d40423e4040423a3d43443a3b454742473031424732334244343745473437424738384247393a42433b3e44463b3d484a30344b4d30344e4f3034484f3535484d3636484c3737484a3839",
 "050040161f090d2026080d272d080d2e37090d13260e0f273a0e0f11281011293c10110e1912151a26121527341215353f12150c1716191828161929371619384116190a111a20121a1a200a122127131a21271b221a211b222227232a1a1f232a20272b311a2032391a202b312127323921273a421a1e3a431f223a422327434e2327000b28330c0f28331018282d10182e331921282d222b282d19222e33232b2e332c35282d2c352e33363d282d363d2e333e45282e464f282e3e4f2f303e4f31330014343a1518343e191f343a191f3b402022343f2326343f202640472126484f272a343f2b2d343f272d4047272c484f2e3034403134343f3538343e394f343a",
 "05004011170c12181c0a1210131318141c13181d1f0918202208182326080d23260e182729080e2a31080e272c0f182d310f1832340a1835370b18383c0e123840131810161920171d192010162127171d21271e25191e1e251f27262c191e262c1f272d2f192730331927343a1921343a22273b42191d3b431e223b422327434e23271015282f161d282f000e30320f1d3032001d33340f1d3537111d383a151d3b401e28282c1e282d311e2832361e28373b1e223c4223283c422122434f2328434f2932282c29322d32333c282d333c2e323d42282d3d422e32434f282c434f2d32292a334f2b2b334f2c2d334f2e3033403133333f3437333e383b333b3c4f3338",
 "05004000063034070f30351011112d10112e3812160d16121617301214313a1516313c171e090d171e0e14171e1522171e2330171e3135171e3639171e3a3c171e3d401f29080a1f290b0e1f240f1d25290f1d1f291e251f29262e1f292f331f2934361f20373f2123373f2426373f2729373f1f2340472123484f242940452429464f2a2e08132f33091334390b132a301421313914212a2f222d3039222d3a400f173a42181d3a411e2442481e243a452528464f25283a44292d454f292d2a2e2e362f332e362a2e373c2f33373c2a2d3d402e333d402a2c41482a2c494f34382e36393c2e363437373a34373b3e383c373b3d422e303d403136434a2e334b4f2e35",
 "0500400008303100053234090e30340f1030351116303211163335171a30351b1e30351f2c1d2a1f2c2e311f243235252c32352d30203531343035353b3033353b34354042161d40421e21404222284042292d3c422e303c3d31353e40313543431f2b4447232b484a242b4b4e262b4f4f282b43462c31474a2c31484a32334b4f2c314b4f323510153638161a36381b243638252b36382c323638333d3636333c37381217393c181a393c1b20393c2126393c2733393a343b393a27313b3c32383b3c171c3d3f1d203d4021263d3e21263f4021264144212645482126494c21264d4f272c3d3e272c3f402d303d4031363d3f272c4144272c4548272c494c272c4d4f",
 "0500400008303100053234090e30340f1030351116303211163335171a30351b1e30351f263032272e30321f243335252e33352f3730322f373335383c3033383c34354042161e40421f234042242a43431f2644472326484c24264349272a4a4e272a4f4f282a40462b2d40462e2f3d3e30353f463034474b2b31484b32334c4f2b314c4f323510153638161a36381b243638252b36382c323638333d3636333c37381217393c181a393c1b20393c2126393c2733393a343b393a27313b3c32383b3c171c3d3f1d203d4021263d3e21263f4021264144212645482126494c21264d4f272c3d3e272c3f402d303d4031363d3f272c4144272c4548272c494c272c4d4f",
 "0500400002303403053033060f30310d0f32341015303210153334161930341a1d30340f1235391314353a151735371517383d181a353a181a3b3e1b1d353b1b1d3c401e2230331e2234371e20383d2122383d23273034232735372327383a23273b3d1e223e3e1e223f4223253e4226273e422121434f2222434f232743482327494f282a3036282a373c2b2d30362b2d373c2e3230332e3234362e3237392e323a3c282c3d3e282c3f402d2f3d4030323d40282c4144282c4548282c494c282c4d4f33373033383c30333d4016303d4031334145192f41473031484a30334b4f303333373437383a34373b3c34373d4f34363334383e3536383e3739383c3a3c383a",
 "0a00400001303502033035040530350607303500043636010437370304383804043939050536390607363b080a3033080a34370b0c30300b0c31370809383b0a0c383b080a3c3d0b0c3c3e0d0e30340f1032340d0e35390f103539111333351113363914163638141739390d0f3a3e10123a3e13153a3e16163a3e17193a3b171a3c3c171b3d3d171c3e3e0c0e3f410f0f3f4210123f421012434613133f4714143f4815163f44151645481516494b17173f4a18183f4a19193f4a1a1a3f4a17184b4e191a4b4f1b1c3f431d1e3f431b1e44461b1e47491f2042441f204547212245471f2448491b1d4a4c1e214a4c22234a4c24254a4c1b204d4f21254d4f26274d4f",
 "0500400008303100053234090e30340f103036111530331115343511153638161930341a1d3034161935381a1d35381e213034222630341e2635361e263738272a30342b303034272b35382c30353831343034353830343138353731383838393a30383b3d30323b3d33343b3d35383e463031474f30313e4a32354b4f32351217393a181b393a15183b3d191b3b3d1c20393b1c203c3d2125393b21253c3d2626393d181f3e3e20263e3e1b263f3f1d26404221264345212646482126494c21264d4f2729393d2a2c393d2d31393c2d313d3d3236393a373b393a32343b3d35383b3d272c3e3e2d353e3e27323f3f27304042272c4345272c4648272c494c272c4d4f",
 "0a004000023032000233350304303505063035000436360104373705063637030438390506383a070b3031070b3233070b3435070b36370708383a090b383a07093b3d0a0b3b3e0c0d30300c0e31310c0e32340f1132330f1234340c0d353a0e0f353a101235361012373a0c0e3b3d0c0e3e3f0f103b3f11123b3f0d1040400e10414311124043111244461313353814153638161638381316393b1718393b13153c3f1315404316183c3f1618404313144447151844471416484b1718484a17184b4e19193b3e1a1c3c3e191b3f411c1e3f41191e42431f204243191c44461d224446191a474b1b1c474b1d1f474b2025474b19194c4f1a1b4c4f1c1f4c4f20254c4f",
 "0a054000072328080f1f280007292e080f29321013181f101320281013293010133139151b0015141b161a14171b29181b1b29141b2a30141b31361418373e191b374f1c20000f1c2010141c20151f1c20202b212700132127141b21271c232127242b1c212c351c21363e22272c342227353e1c213f4422273f441d27454a1c274b4f28371012283713152837161928371a1c282f1d22282f232a30371d243037252a383c1014383c151e3d4313193d451a1e38411f243841252a42471f274247282a282e2b322f342b32283433372834383b282c3c44282c454f2d303c4531343c4435402b2f41472b2f3540303541463035353a363e353a3f433b4436393b413a40",
 "0a0040000230320002333503043035050630350004363601043737050636370306383a070b3031070b3233070b3435070b36370708383a090b383a07093b3d0a0b3b3e0c0d30300c0e31310c0e32340f1132330f1234340c0d353a0e0f353a101235361012373a0c0e3b3d0c0e3e3f0f103b3f11123b3f0d1040400e1041431112404311124446131435381314393a1515373a1617383a13153b3e13153f4316173b3e16173f4318183a3f19193b3f1a1b3c3f1c1d3e3f181b40431c1e40411c1e42431f1f424313144446151844461316474817184748191a44481b1c44481d1f44481517494c1819494a18184b4e19194b4f1a1c494c1a1c4d4f1d1f494b1d1f4c4f",
 "0a05401218131910181a1e191c0013191c141e1d2700101d2711131d2714181d27191e00062329070d23290e141f230e142429151e1f25151e26291f271f251f27262900152a2c00152d2d00152e300f15313616272a2c16272d301627313316273436111b373a151b3b4f1c1f37401c1f414f2027373d20273e42202743472027484f28371012283713152837161928371a1c282f1d22282f232a30371d243037252a383c1014383c151e3d4313193d451a1e38411f243841252a42471f274247282a282e2b322f342b32283433372834383b282c3c44282c454f2d303c4531343c4435402b2f41472b2f3540303541463035353a363e353a3f433b4436393b413a40",
 "0500400006303100053233070f30310d0f32331016303210163333171e3031171e32331f283031293230311f2932332a323233333b30313c3f3031333b32333c3f323300113437121334371113383814163438171b34381c1f343820223438232534382626343827273438282a34382b2d34382e32343833353438363934363a3f3436363c3738121b393a15183b3d191b3b3d1c20393b1c203c3d2125393b21253c3d2626393d181f3e3e20263e3e1b263f3f1d26404221264345212646482126494c21264d4f2729393d2a2c393d2d31393c2d313d3d323b393a32343b3d35383b3d272c3e3e2d353e3e27323f3f27304042272c4345272c4648272c494c272c4d4f",
 "0a00401a1a3c3c1a1a3d3e1a1a3f3f1b1b3d3d1b1b3e3f15164242171942421a1a40421b1b40421c1c3e3e1c1c3f3f1d1d3f3f1c1d40401c1c41421d1d41421e1e41421f1f42421415434316184343191a43431b1d43431e1e43431414444615154446161644461717444618184446191944461a1a44461b1b44461c1c44461d1d44461e1e44461f1f43441f1f454614154748161747481516494b1717494c1818474a191947481919494a18184b4e19194b4c19194d4f1a1c47471a1c48481a1a494b1b1b494b1c1c494b1a1a4c4d1a1a4e4e1a1a4f4f1b1b4c4f1c1c4c4f1d1f47471d1f48481d1f49491d1f4a4a1d1f4b4b1d1f4c4c1d1d4d4f1e1e4d4f1f1f4d4f",
 "0a05400f14171f1517131f181c0014181c151f1d1e001f1f21001f222810172228181f000d2324000d252a0e1420240e14252a1519202a1a1e202a1f22202a2328202a293010162930171c313710143137151c29301d222930232a31371d243137252a383c1014383c151e3d4313193d451a1e38411f243841252a42471f274247282a00092b2e0a112b2f121b2b2f1c272b2f0f1930331a273033101834371927343728312b302831313732392b30323931373a412b3042472b303a403137414631371218383e191c383e1d22383e232a383e2b31383e3238383e3943383a39403b3e19273f401b2741431e2744491b274a4f282d3f44282d454f2e353f45363c3f43",
 "050528272e484a272e4b4f2f36060b2f360c122f32131d3336131d2f361e282f3629332f36343c2f333d4534363d452f32464b3336464a373a09103b3f0b10373b11163c3f1116373f171f373a20283b3f2028373a29393b3f2939373c3a403d3f3a40373a41483b3f4146404410154047161940481a1c40491d1f40462028474f2024474f252840462931474f292b474f2c3140493234404835374047383b40443c42",
 "0a0540000f1f2410121924001225270012282a131912181319191d13191e241319252a1a2010121a20131a1a201b221a20232a2124101d2528101d21281e232128242a293010162930171c313710143137151c29301d222930232a31371d243137252a383c1014383c151e3d4313193d451a1e38411f243841252a42471f274247282a00092b2e0a112b2f121b2b2f1c272b2f0f1930331a273033101834371927343728312b302831313732392b30323931373a412b3042472b303a403137414631371218383e191c383e1d22383e232a383e2b31383e3238383e3943383a39403b3e19273f401b2741431e2744491b274a4f282d3f44282d454f2e353f45363c3f43",
 "05004000023031030630310001323302053233070d30310e0f30310d0f323310143033151c30331d2530332627303328283033293230312932323333383033393f3033001134381214343a1517343a181e3436181e373a1f2434371f24383a252e3435252e36372f363437373c34372527383a2831383a3239383932393a3a15183b3e191b3b3f1c1f3b3d1c1f3e3f20203b3f21223b3f23253b3f26263b3f1d2240422326404221264345212646472126484a21264b4c21264d4e21264f4f27293b3e2a2b3b3e27293f412a2b3f41272b4245272b4647272b484c272b4d4f2c2d3b3e2c2d3f422c2c43482c2c494f2e313b3d2e313e3e2e313f4032383b3c32363d3f",
 "0505400b150912161b07121c2100091c210a122226000822260912070c1318060c191a0d13131a142613151426161a03061b2207091b220a111b220006232500062629070b23290c112329121a1b221b261b22121923291a262329000a2a2e030a2f350b102a3511162a350509363d0a0b363f0c0f363d0c0f3e431016363b10163c4010164148171e2a33171e3438171e393d171e3e45171e464b1f262a301f2631351f26363e1f263f471f26484a1f264b4f273400072734080927340a10272d111b2e3411142e34151b353c080e353c0f123539131b3a3c131b3d400d133d40141b4143101b4448141b27321c1f333d1c1f3e451c1f46491c1f273f2021273f2223",
 "05051b404f20232734242a353b242a3c46242a474f2427474f282a27322b32333a2b32272f3339303a33393b442b323b41333942443339454f2b2f454930344548353927333a3f27334045272c4649272c4a4f2d33464c343a3a41343a42463439474a3b403a3e41463a3e3b423f46",
 "0500400002303000023131030530300606303007073030080930300304313105053131060731310000323200003334010132320101333402023232020233330303323203033333040532320c0d30300e0e30300f1f30300d0e31310f0f31311c1f31310d0e32320d0d33330e0e33340f0f32320f0f33351c1d32361e1f32361c1f37381c1f393b2022303423253034202235372022383923253539262630392727303928283039292930392a2a30392b2b30392c2f3032303330322c3333342c2e353920233a3c24253a3c22253d3e22253f3f2225404126263a4027273a4026274141282a3a3c2b2d3a3c282a3d3e2b2d3d3e282d3f3f282d4041282c494c282c4d4f",
 "0505400b120e12131c06121d26050b1d260c1209161314172613140815151616261516050a171d0b12171d131c171d1d26171d00071e250007262b080c1e2b0d111e2b12191e241a261e241218252b1926252b272c0010272c111d2d300515313509152d31161d3235161d363a10153b3e1015363a161d3b3e161d3f4410143f4615183f43191d4448191d27331e24343b1e242734252b353b252b3c441e2145491e213c462224474f22243c45252b464f2528464f292b00082c3209122c32040a333a0b12333a13262c2f13263033131d343a1e26343a080f3b3d0a0f3e4310133b46141a3b3e141a3f4314174449181a444a1b263b401b2641451b21464922264649",
 "0505171b264a4f272e2c352f352c352735363927353a3e272d3f48272d494f2e313f462e31474b32353f4a363e2c30363e3135363a363d3b3e363d363a3e423b3e3e42363e43493f4f2c2e3f4a2f313f4932343f4135434244353f4548353b",
 "0500370000303000003131010130300101313100003232010132320202303002023131020232320000333300003434010133330101343402023333030330300303313104043030040431310505303005053131060630300606313103033232030333330404323205053232070730300707313108083030090930300c0c30300d0d30300d0d31310e0e30300e0e31310f0f30300f0f31312222303023233030242430302525303025253131262630302626313127273030272731310d0d32320e0e32320d0d33330e0e33330e0e34340f0f32320f0f33330f0f34340f0f3535",
 "050540070e0e170f140e120f1413170407181e080a181e0b14181e151d10161e260816151d171e1e26171e00071f260007272c080c1f2c0d111f2c12191f251a261f251218262c1926262c00092d320409333d0a0e2d390a0e3a430f132d340f13353c0f103d4411133d4614172d3e14173f4918262d3118263235181f363e2026363e181b3f461c203f461820474c21263f482126494f2730081531391015272f161c3039161c27311d2432391d242733252c3439252c3a4010153a401620414510164147171a41481b1c41491d203a3e212c3f45212c4647212c4848212c494f212c272c2d3a2d322d3a333b2d33333b343a3c442d343c44353a454f2d314549323a",
 "05050a27373b3e27373f42383d3b423e453b42272f43482729494f2a2f494f3034434b35384349393f4347",
 "05002e0000303000003131010130300101313100003232010132320202303002023131020232320000333300003434010133330101343402023333030330300303313104043030040431310505303005053131060630300606313103033232030333330404323205053232070730300707313108083030090930300c0c30300d0d30300d0d31310e0e30300e0e31310f0f30300f0f31310d0d32320e0e32320d0d33330e0e33330e0e34340f0f32320f0f33330f0f34340f0f3535",
 "050540070e0e170f140e120f1413170407181e080a181e0b14181e151c1016151c171e1d2610161d26171e00071f260007272c080c1f2c0d111f2c12191f251a261f251218262c1926262c00092d320409333d0a0e2d390a0e3a430f132d340f13353c0f103d4411133d4614172d3e14173f4918262d3118263235181f363e2026363e181b3f461c203f461820474c21263f482126494f273110152731161c27311d232731242c3235101d3639101d32351e2c36391e2c3a4010153a401620414510164147171a41481b1c41491d203a3e212c3f45212c4647212c4848212c494f212c272c2d3a2d322d3a333b2d33333b343a3c442d343c44353a454f2d314549323a",
 "0000402e2e42422d2d43432d2d44442e2e43432e2e44442c2c45452d2d45452e2e45452f2f41412f2f42422f2f434330374143383b41432f2f4445303a4444303a45453b3b4445292949492a2a48482a2a49492b2b46462b2b47472b2b48482b2b49492c2c46462c2c47472c2c48492d2d46472e2f46472d2f48482d2f4949303446473034484935374649383b464926264f4f28284b4b28284c4c27274d4d28284d4d27274e4e27274f4f28284e4f29294a4a29294b4b2a2a4a4a2a2a4b4b29294c4c29294d4f2a2a4c4f2b2b4a4c2c2c4a4c2d2d4a4c2e2e4a4c2f2f4a4c30324a4c33354a4c36374a4c2b2b4d4f2c2c4d4f2d2d4d4f2e2e4d4f2f2f4d4f30354d4f",
 "050540070c1018060c191a050c1b1c040c1d200d1310150d131620000921270009282c0a0e212c0f13212c141c1015141c161c1d2610161d26171c14261d20142621241419252c1a26252c273110152731161c27311d232731242c3235101d3639101d32351e2c36391e2c3a4010153a401620414510164147171a41481b1c41491d203a3e212c3f45212c4647212c4848212c494f212c00072d3308102d33111a2d331b272d3328332d33343d2d333e462d2f474f2d2f3e45303346493033050a343a0b13343a141d343a1e26343a272f343a3039343a3a42343a434834364347373a08133b3e14263b3e27373b3c38453b3c27363d3e37443d3e0b163f4217273f42",
 "05050b28373f4238423f420e184347192543451925464726344347353f43471520484c2126484f272c484f2d38484c",
 "000540111a0d120d1a13150910161a111a161a1d25010c1b250d0f1b2510151b25161a070c1b220d141b22151d1b221e251b220608232809102328111923281a252328263000062630070d26300e1026301114262b151e2c30151e26301f24263025283134001a353c131a31381b21393e1b2131382228393d22283e4f22243e4f2528060a292f0b11292f121a292f1b25292f0714303208143336151d30361e2530360910373b111a373b0d1a3c3e111a3f441b25373c1b253d411b2542441d25454f262f292d303b292d3c44292d454f292d262d2e342e352e34364f2e2f363e3034262c353d2d32353d333c3538333a393d262d3e422e363e42262f434926324a4f",
 "0000402e2e42422d2d43432e2e43432f2f41412f2f42422f2f43432d2d44442e2e44442f2f44442c2c45452d2d45452e2f4545292949492a2a48482a2a49492b2b46462b2b47472b2b48482b2b49492c2c46462c2c47472c2c48492d2d46462d2d47472e2e46472f2f46472d2f48482d2f494926264f4f27274d4d27274e4e27274f4f28284b4b29294a4a29294b4b2a2a4a4a2a2a4b4b28284c4c28284d4d28284e4e28284f4f29294c4c29294d4f2a2a4c4d2a2a4e4f2b2b4a4c2c2c4a4a2c2c4b4c2d2d4a4a2d2d4b4c2e2e4a4a2e2e4b4c2f2f4a4a2f2f4b4c2b2b4d4d2b2b4e4f2c2c4d4d2c2c4e4f2d2d4d4d2d2d4e4f2e2e4d4d2e2e4e4f2f2f4d4d2f2f4e4f",
 "000540111a0d120d1a13150910161a111a161a1d25010c1b250d0f1b2510151b25161a070c1b220d141b22151d1b221e251b220608232809102328111923281a252328262f0006262f070d262c0e132d360e13262d141c2e33141c34381416343c171c26361d2026362122262c23282d362328373d1d22373d23283e4f1f243e4f2528060a292f0b11292f121a292f1b25292f0714303208143336151d30361e2530360910373b111a373b0d1a3c3e111a3f441b25373c1b253d411b2542441d25454f262f292d303b292d3c44292d454f292d262d2e342e352e34364f2e2f363e3034262c353d2d32353d333c3538333a393d262d3e422e363e42262f434926324a4f",
 "0000402e2e42422d2d43432e2e43432f2f41412f2f42422f2f43432d2d44442e2e44442f2f44442b2b46462c2c45452c2c46462d2d45452d2d46462e2e45462f2f45452f2f46462a2a48482b2b47472b2b48482c2c47472c2c48482d2d47472e2f47472d2d48482e2f48482a2a49492a2a4a4a2b2b49492b2b4a4a2a2a4b4b2a2a4c4c2b2b4b4c2a2a4d4d2a2a4e4f2b2b4d4d2b2b4e4f2c2c49492c2c4a4b2c2c4c4c2c2c4d4d2c2c4e4e2c2c4f4f2d2d49492d2d4a4a2d2d4b4b2d2d4c4c2d2d4d4d2d2d4e4e2d2d4f4f2e2e49492e2e4a4a2e2e4b4b2e2e4c4c2e2e4d4d2e2e4e4e2e2e4f4f2f2f49492f2f4a4a2f2f4b4b2f2f4c4c2f2f4d4d2f2f4e4e2f2f4f4f",
 "0005400c101317111610170916181a08161b1d06081e28090c1e280d161e220d162328060c292b060c2c330d16292d0d162e3308163436091637390c123a4013163a42171d1016171d171e171d1f26171d272d1e250f151e25161d1e251e241e25252d171e2e341f252e34171f353b2025353b171f3c40171f414520253c432025444f2632001026331113262c141a2d33141a262c1b22262c23292d331b212d33222934381216343a171c343a1d22343a23293b4019233b402429414f2324414f2529262a2a362b2f2a3630382a3030383136394f2a2c394f2d2d394f2e30393e3136262937422a2d3742262d4347262d484f2e3137402e31414f323c373a32383b4f",
 "0005400b11121812151018080c191e0d15191e060b1f27060b282a0c151f240c15252a161c1015161c161c1d2510151d25161c161d1d24161d252a1e251d221e25232a262d1015262d161c2e3310132e33141c262c1d23262c242a2d331d232d33242a343b1219343d1a1d343e1e22344f2323343a242a3b3f242a404f2425404f262a060c2b31070c32370d132b300d133137141b2b30141b31371c252b301c253137262e2b30262e31372f382b312f383237393d2b30393d31373e462b32474f2b2e0a10383c111a383c0e1a3d3f121a40441b1f3840202438401b2141472224414e252a383f2b30383f3134383f353b383e252b40442c3340442530454a25324b4f",
 "000540111b10120d1b13150b1b1618091b191b070e1c21060e2227060e28290f1b1c240f1b2529060f2a2f070f303610162a36171b2a360912374013173743181b37441c2310171c231824242b1019242b1a241c2b252a1c2b2b2f1c223037232b30371c24383e1c243f421c2443441d24454e252738432527444f282b3842282b434f2c3410122c3613152c33161b3436161b2c321c2633361c262c32272f3336272f2c313038323630382c36393b2c363c3d2c2f3e4330363e422c30444a2c324b4f373c141a373c1b1e373a1f283b3c1f28373c292e373c2f32373c3336373c373d3d3e1d283f442328454923284a4f23283d3e29343f44292e4549292e4a4f292e",
 "0005400c101628111515280c1529310c15323c161f1527161f283b202b1627202b2839303210122c3213182c32191d2c321e222c30232e3132232e2c322f342c32353c12154042161940431a1d40431e234043242c4041242c42432d323d402d324143192344452123464c2427444a24274b4f282c444a2d30444a282e4b4f2f324b4f33341116353813163337171b383c171b33361c2237391c223a3e1c1f3a3e2022333c23243d3f2324333f2526333f27284043232844472328484a23284b4f23283334293535362935373a292f373a303533373639383a363933393a3b33383c403b3d292e3e40292e3b3e2f323b3d33384144292e4548292e494c292e4d4f292e",
 "0005403031101432341014303415173034181b353913173538181b393c181b30361c1f3036202337391c233a3a1c233b3e1c1f3b3e20223b3e23233f4f232330372427303728283037292930372a2d383b2427383b282d3c3d24283c3d292d3e41242842462428474a24284b4f24283e41292d4246292d474a292d4b4f292d12164042171b4041171b42431c2040432128404221284343292f4041292f4243192344452123464c2426444a24264b4f272b4449272b4a4f2c2d444c2e2f464c2c2f4d4f30342e313034323535392e31353932353a3c2e313a3c32353d422e34434f2e2e303c3637303b383930393a3b30313c413031424f32353c3d32353e4f36383c3e",
 "050540040a131e0b0e101e0f12101e1316101e04061f270406282d07091f2d0a0d1f2d0e161f270e16282d171f1015171f161c2023101c2428101c171d1d251e281d25171e262d1f28262d040c2e34050c353c0d162e350d16363c171e2e351f282e35171f363c2028363c09103d4411143d47151b3d44151b454a1c283d411c2842461c2847491c224a4f23284a4f293110162931171d323a1015323a161d293a1e21293a22252933262c343a262c3b4010153b401620414510164147171a41481b1c41491d203b4621263b46272c474f2127474f282c292d2d3a2e322d3a333b2d33333b343a3c442d343c44353a454f2d314549323a29343b3f29344045292d464f",
 "0505052e34464b353d3b403e453b4035414143353d4449",
 "0005403031101332341013303414163034171b353713163537171b383b1519383c1a1b30341c203034212635361c2637381c26393d1c1d393e1e20393a21263b4121263034272c3539272c30332d3234392d323a4127273a41282b3a412c2e3a3e2f323034333a3537333a3839333a3a3d33353a3c363930303b3f31333b3f34383b3f1215404216164042171b4041171942431a1b42431c1e40411c1e42431f2140421f21434322274041282c40412d2f40413033404122264243272b42432c3142431920444521234445212346482223494c242744472427484a24274b4d24274e4f282c4446282c474a2d2e44472d30484a282b4b4f2c2e4b4f2f314b4d2f324e4f",
 "050540071110170411181e121810161218171e19201017212910171920181e2129181e04061f2e070f1f2e10161f271016282e171e1f26171e272e1f241f2e25291f2e040a2f3d0b102f3d11142f3d15182f3d19202f3621292f361921373d2229373d0a113e4412183e4419203e4421293e44111c45481d2945481722494f2329494f2a3210162a32171d2a2e1e302f321e30333910163339172033392128333929302a3131372a31383f3235313f3639313f2a3040482a30494f313940453139464b3a4010143a40151e4147101941491a1e3a441f243a442529454f1f24454f25293a3e2a343f432a3444472a34484f2a343a42353b4348353b3a443c3f3a414046",
 "0005401215404013154142161640421718404017184142191a40421b2040401b2041411b204242212140422223404224264042272940422a2c40412d2f40402d2f41412a2f42423033161930321a2733351a273035282930322a3433352a34303435363032373930334040303241423638161a36381b27393b1a1f393b2027363b282936382a30393b2a30363b3134363a353a171c43441d1f43431d1f444420214344222543441d254545212346482223494c2425464b24254c4f2628434526284649292b4343292b4446292b47492c2c43462d2e43462c2d47492e2f474926274a4f282a4a4c282a4d4f2b2d4a4c2b2d4d4f2e2f4a4c30314a4c2e304d4f31324d4f",
 "050540081410160414171e151b1016151b171e1c2b10131c2b14171c23181e242b181e040f1f2f10121f2f13181f261318272f19211f261921272f222b1f26222b272f04133037141b30371c233037242b3037091a383c0a1a3d3f1b23383f242b383f0c1840420e18434619214046222b4046141d47491e2b474919254a4f262b4a4f2c331016343a10162c32171e333a171e2c341f262c34272f353a1f27353a282f2c323036333a30362c33373e343a373e2c323f472c32484f333a3f44333a454a3b4210143b42151b3b421c233b42242a3b422b323b4233393b423a3f3b414046434413284344293e454616284546293b474f1923474f2429474f2a2d474f2e38",
 "000540121540401315414216164042171b404017184141191b4141171942431a1b42421a1b43431c1e40411c1e42421c1e43431f2140411f2142421f2143432223404124274041282a40412b2c40412d2f40402d2f41413033404030324141222642422226434327284243292a42432b2b42432c2e42422c2e43432f314242191f444520204445212244452323444521234646212347482222494a2323494c24254447262744472425484a2627484a24244b4d25274b4d24254e4f26274e4f282a44462b2c4446282c4748282c494a2d2d44472e2e46472d2e484a2f30484a28294b4f2a2b4b4f2c2e4b4d2c2e4e4f2f2f4b4d30304b4d31314c4d2f324e4e2f324f4f",
 "05054010171015181f10151017161d181f161d2023101d2427101d282f1016282f171d10151e261015272d16181e2d191b1e2d1c251e25262f1e251c25262d262f262d30351016363c1016303c171b303c1c203d401019414710193d441a2045491a203034212d3538212d393b212d3c40212d4144212d4547212d484f2127484f282d10162e35171d2e351e2e2e321e2e33351017363c181f363c2026363c272e363c2f352e34363d2e342f35353c363d353c3e432e363e43373c444f2e334448343c0c123d4413183d44191e3d441f273d44111a454a1b1f454b2023454f2427454f28333d41283342462833474928334a4f343c3d413d443d413438424a39404247",
 "05054010161018171d1018101d191d101d1e22101223351315233516182335191d23351e251018262e10181e251921262e19211e2e22261e2e272a1e2e2b301e2e31351015363f161a363f0c114043121a40431b2e36391b2e3a3e1b2e3f411b2e424310164448171c44481d254448262e44481721494f2225494f2629494f2a2e494f2f3610152f36161d2f361e282f362932373d1017373d1820373d2129373d2a322f36333b373d333b2f363c41373d3c412f374245383d42452f33464b343b464a3e4210153e42161e4347131a43491b1e3e461f233e462428474f1f24474f25283e46292e3e462f32474f292b474f2c323e443338454933383e40394341463941",
 "05054010251012263d1012103d1315103d16181015192316271923283d191e283d1f233e4310133e4314173e411823424318234447141a44481b1d44491e21444f22231017242b10172c3418222434232c24342d342434353924343a40242d3a402e344144242941442a344547242b45472c304547313448482434494a24334b4f242e1013353f0c13404214173542181c35420e17434411174549181c4347181c484b1d233542242935421d234347242943471d2348491d234a4f2426484f2729484f2a36353b2a363c402a304145313641452a2f46492a2f4a4f3032464b3336464a373b35403c3f3540373a41483b3f414640443538454835384046393c40443d42",
 "0505400c0f40431010114311131036111337431416103f171b1c38142240411422424310154446161b444614184749191b474a1c1e44481f2244481c20494c2122494f23254046262940462a2e40442a2e45462f324046343817303338314133384244333845462325474f2627474f282b474a282b4b4f2c3847472c3848482c2e494f2f36494b3a4210123a4313143a4315173943181c39431d20394321253943262a39432b2e393b2f42393b43473c3d2f453e3f2f4340412f3942432f3940433a3d40433e424447141944481a1c44491d1f444a202244472328484923284a4f2328444f292a444f2b2c44482d2f494f2d2f4446303447493034444835374447383d",
 "0505400c0f40431011404312154043161a4043101444471516444817184449191a444a1b1e40451b1e46471f2440441f2445471b1e48491f2448491b244a4a1c244b4f25274046282940462a3040432a30444631354042363a40423136434637384346393a4346252a47492b304749313347493439474925284a4f29344a4a29314b4f40401018404019354141101f414120354041363d3b413e403b3c41463d414144424412164244171a42441b21424422284244292f424430364244373a42443b3f4547161a45481b1d45491e1f454a202245472328484923284a4b23284c4f23284547292e4849292e4a4b292e4c4f292e454a2f3145493234454835364547373b",
 "0a0540141a1117101a181d1b1d101d1e21101d0e161e240e16252b171d1e2b1e211e2b2224101d2527101d22271e232227242b282e1016282e171d282e1e22282e232b2f361014373f10142f4115172f34181e353b181e3c40181e4145181e2f351f25363d1f252f35262b363d262b3e431f2544471f253e4726283e47292b0e172c3118222c310f1732391822323923282c32292f2c3223283339292f333930362c3130363239373c2c32373c33393d422c3243472c323d4533353d443639141f3a3c202d3a3c2e3b3a3c3c413a3c16213d40222c3d402d3f3d3e2d3c3f401b214144222941442a304144313a41441b1f464f2024454f253045452528464f292c464e",
 "0505400c0f404310134042101343441418404419214041191c42441d21424411164548171745491819454a1a1b454a1c1e45481f2145481c1f494b2021494f222540442225454826274048282940482225494a22254b4f2627494f2829494f2a2d40442a2d45482a2d494a2a2d4b4f2e3240432e3244472e3248482e32494b33364044333645463334474a3536474937394044373945483a3b40463c3d404540421013404214174042181d40421e274042282c40422d344042353b40423c3f3e414043434413184344191f4548161b45491c1f4346202847482025494b2025474b262843462931474b292b47482c31494b2c314345323646493236434737384346393e",
 "0a054020261013172614171426181b14261c1f272f1013272f1417272f181c272f1d1f13242024132425281324292c13242d30252f2022252f2327252f282c252f2d301421313722263137272b31372c2f31371627383b282f383b19273c3f282f3c3f1a204046212440461d24474b1b244c4f252940462529474f2a2b404c2c2f404730361014373a10143035151b363a151b30341c233034242a35371c2a383a1c2a30322b3933352b39363a2b32363a333930343a403034414535373a43383a3a423b3d111b3b3d1c283b3d29353b3d36403e40131a3e401b283e4029363e40373e4144171c41461d204144212745472127414328324143333a4447282c44472d37",
 "0505400c0f404310134042101343441418404214184344192040411920424411164546171a454614184749191a474a1b2045471b2048481b2049491b204a4c2123404424264044272940442a2d404421264546272d454621274748282d47482123494a21234b4f2425494f2626494f2727494a282a494a2b2d494a272a4b4f2b2d4b4f404410154044161940441a21404422294548161c45491d20454a2125454a262940422a3343452a3346472a33484a2a3340443438454834384046393b40443c3e2e3440412e34424435394042353943443a3d40413e423f413a3c42443d4042442e3045482e30494b313345473133484b3434454a3536454937384548393c4547",
 "0a054020231016242810162023171e2428171e292d1016292d171e2e3210182e32191e33371013383a1013333a1418333a191e3b3c111e3d3e131e3f44141a3f451b1e20251f24262a1f242b2f1f2430341f2420342526203427282034292a20342b2c353b1f25353b262c3c401f263c40272c41441f244144252c45471f274547282c20252d31202532381a1e40401f2539401b2541421f2543471b1f484f2025484f262d2d31262d32352629363f2a2d363f262940472629484f2a2d40442a2d454c2e322d3333382d332e33343a3438343a2e323b412e32424533353b4436383b43393c2d353d402d3541432d3544472d35393f363a4044363a393b3b423c403b3f",
 "0505400c0e40430f0f40431011404210114345121540431215444516174045181c40421d22404223284042181a43451b20434521244345252843451216464817174649181a4647181a484a1b1d46471b1d48481b1d494b1e2046481e20494c212446492528464921244a4b21244c4f25254a4f26274a4f28284a4f292940442a2e40422a2e4344292b45482c2e4548292b494a2c2e494a292e4b4c292c4d4f2f3540412f3542432f324446333544462f324748333547482f30494b3133494b3435494a363740453637464938394044383945483a3b40423a3b43463c3d40423c3d4345404110254041263d3e413e403e4141434245121b42461c284243293f4445293d",
 "0505400c0f40400c0f4142101140421215404216184042191d40421e23404224264042272940422a2f40423034404235374042383b40423c3d40423e4124403e4141420e1243451316434413164545171b43441c2143441721454522254345262943452a2e43452f32434533374345383a4344383a45453b3f434512194646141847491919474a1a1a46481b1e46471b1e48481a1c494b1d1e494b1f2246481f2249491f224a4a1f214b4f22224b4f2323464f2424464f2525464f2626464f272a464927274a4f282a4a4a282a4b4f2b2e46482b2e49492b2e4a4a2b2b4b4f2c2e4b4f2f3246472f324848333346482f30494b3133494b343b46463434474a35394749",
 "0505400c0e40430f0f4043101140421011434512124043131540431215444516174045181a40421b1e40421f2340422426404218184345191e43451f2343452426434512194646141847491919474a1a1a46481b1e46481a1c494b1d1e494b1f2246481f2249491f224a4a1f224b4f2323464f2424464f2525464f2626464f272940422a2e40422f3540412f354242272943452a2e43452f314345323443453535434536384043393b404336374445383b44453c4140403c4141413c3c42453d3e42443f404243272a464927274a4f282a4a4a282a4b4f2b2e46482b2e49492b2e4a4a2b2e4b4f2f324648333346482f30494b3133494b343b46463434474a35394749",
 "0a0540202610112026121920261a1f202620262026272d20262e32202633372026383c272e1014272e1519272e1a1f272e2026272e272d272e2e33272e3438272e393c1a1d40421e203d4521243d41212442451b1d4a4f1e1f464f2024464a20244b4f25293d42252943452527464f2829464f2a2b3d432c2e3d432a2e44462a2c474c2f351013363910132f3914172f39181b3a3d10143a3d151b3e4213183e44191b2f351c22363b1c222f3b23262f3b272a3c411c2342471c233c42242a4347242a2f342b33353a2b332f333439343a34393b3d2b353e412b3542472b353b4436392f303a4531323a4433343a4435363a43373a3a3f373a40423b413a3b3b403c40",
 "0a05401a1d40421e1f40432022192820222938202240402020414321224143232a1621232a2227232a282c23252d39232540412325424326294041262942432a2a4043202244451f2246471d20484a2122484a1c1d4b4d1b1d4e4f1e224b4c1e224d4f23264447272a4447232a484923244a4f25264a4f27284a4f292a4a4e2c331b1f2b3320242b3325282b3329302c33313734371c2934372a37383a1626383a27373b3d19293b3d2a363e3f17273e3f283740431a2140432227404328284043292940432a2f404330372b2b40432c2f40422c2f43432b2b444a2c2c44472d2f4445303140433031444532323844333338443435384436374043383f383a383b4042",
 "0a05401a1d40401b1d41421e1e40421f2040401f2041411f20424321214043222340422223434324264041242642422426434327294041272942432a2a40432b2b40432c2d40422e2f40422c2d43432e2f43433030404331314043323240433333404334344043353540433636404337374042383b4040383a41421f1f4647202044471d1e484a1f20484a2122444623254446212547482125494a1c1c4c4d1d1d4b4d1e1e4b4d1b1e4e4e1b1e4f4f1f214b4d1f214e4f22234b4f24254b4f26274447282944472627484a2829484a26284b4d29294b4d26264e4f27294e4f2a2a44452b2c44452d2d44452e2f4445303444452a2c46462a2c47482a2a494c2b2b494a",
 "0a05401a1b40401c1c40401d1d40401b1c41411c1c42421d1d41411d1d42421e1e40401e1e41411e1e42421f2040401f1f4141202041411f1f42421f1f434320204243212140412121424322224043232340432424404325254043262740412829404126274243282942432a2a40432b2b40431f1f46461f1f47471e1e48481f1f48481d1d4a4a1e1e49491e1e4a4a1f1f49491f1f4a4a20204445202046482020494a212244452122464a232544462325474a262b44451c1c4c4c1c1c4d4d1d1d4b4b1d1d4c4c1d1d4d4d1b1b4e4e1c1c4e4e1d1d4e4e1b1b4f4f1c1c4f4f1d1d4f4f1e1e4b4b1e1e4c4c1f204b4c21254b4c1e1e4d4f1f1f4d4f20224d4f23254d4f",
 "0a0a4012130a0c1415080c0f120d0f13150d0f16170507181803071616080f1718080f080a14150b0c12150d0f10110d0f121510181010101811121014131515181315191902081a1a00081b1c00011b1c02081d1f00031d1f04082023000824250008191b090b1c1f090b2023090b191d0c0e1e210c0e191c0f111d1f0f11191a12151b1d12140304181900041a1b00041c1c00041d1f050518190608161905081a1c05081d1f00032024000325270002282904042027050520260608202306082426090b16190c0e1619090b1a1d0c0e1a1d090b1e200c0e1e20090a21240b0d21220f10161c0f101d1f1111161e1212161d131516181315191c1616161917191618",
 "0a052e1a1a40401b1b40401c1c40401d1d40401b1b41411c1c41411c1c42421d1d41411d1d42421c1c4c4c1c1c4d4d1d1d4a4a1d1d4b4b1d1d4c4c1d1d4d4d1b1b4e4e1c1c4e4e1d1d4e4e1b1b4f4f1c1c4f4f1d1d4f4f1e1e40401f1f40401e1e41411f1f41411e1e42421f1f42421f1f43431f1f46461e1e48481f1f47471f1f48481e1e49491e1e4a4a1e1e4b4b1e1e4c4c1f1f49491f1f4a4a1f1f4b4b1f1f4c4c1e1e4d4d1e1e4e4e1e1e4f4f1f1f4d4d1f1f4e4e1f1f4f4f",
 "0a0a401617050718180307191a0002191a03071b1f00011b1f02041b1f05071214090b11140c0d1516080d1717080d181b080a181b0b0d1c1d080d1e1f080d080a14150b0c12150d0f0f110d0f121510110e1112150e111012121513151215161a0e0f161a101216181315191a13151b1e0e101b1b11141c1d11131f1f0e0f0304181900041a1b00041c1c00041d1f05051819060816180608191905081a1c05081d1f00032024000325270002282904042027050520260608202306082426090b16190c0e1619090b1a1d0c0e1a1d090b1e200c0e1e20090a21240b0d21220f10161c0f101d1f1111161e1212161d131516181315191a13141b1c1616161917191618",
 "0a052e1a1a40401b1b40401c1c40401b1b41411c1c41411c1c42421d1d40401d1d41411d1d42421c1c4c4c1c1c4d4d1d1d4a4a1d1d4b4b1d1d4c4c1d1d4d4d1b1b4e4e1c1c4e4e1d1d4e4e1b1b4f4f1c1c4f4f1d1d4f4f1e1e40401f1f40401e1e41411f1f41411e1e42421e1e48481e1e49491e1e4a4a1e1e4b4b1e1e4c4c1e1e4d4d1e1e4e4e1e1e4f4f1f1f42421f1f43431f1f46461f1f47471f1f48481f1f49491f1f4a4a1f1f4b4b1f1f4c4c1f1f4d4d1f1f4e4e1f1f4f4f",
 "0505400c0e40430f0f4043101140421011434512124043131540431215444516174045181a40421b1e40421f2340422426404218184345191b43451c1e43451f2343452426434512194646141847491919474a1a1a46481b1e46481a1c494b1d1e494b1f2246481f2249491f224a4a1f224b4f2323464f2424464f2525464f2626464f272940422a2e40422f3540412f354242272943452a2e43452f314345323443453535434536374045383a4043383a44453b3c40423b3c43453d3f40413d3f4244272a464927274a4f282a4a4a282a4b4f2b2e46482b2e49492b2e4a4a2b2b4b4f2c2e4b4f2f324648333346482f30494b3133494b343b46463434474a35394749",
 "050a4000051d29060c20290d1119200d1121291216151c171a131c121a1d22121a232921260007212608101b201116212611161b20171f2126171f1b21202922262029000a2a320b0d2a340e132a3414182a340b10353e111335421418353e14183f46191f2a3320262a33191f343c2026343c191f3d4320263d431920444821264449272c0007272c0810272c11162d321116272c171f2d32171f272b20292c32202933351321363914213a3d17213e4f1c21333922293a3f222940462229474f2229272d2a34272d353d272d3e44272d45492e342a312e34323a2e303b4831343b47353a2a343b3f2a3440422a34434e2a323539353e35393f463a4235393a403a42",
 "0a0a4000002024010120240202202403032024000125260202252603032526000127270203272700002828010128280202282800002929040420240404252504042626040427270505202405052525050526260608202006082121060722230808222306062424060625250606262607072424070725250808242414150f1316180f131415141816181418090b20200c0c20200d0d20200e161920090a21210909222209092323090924240a0a22220a0a23230b0b21210b0b22220c0c21210c0c22220d0d21211a1b00011c1f00011a1b02041c1f02041a1c05081a1c090c1d1f05081d1f090c191b0d12191913161a1b13151c1c0d131d1d0d121e1f0d0d1e1f0e10",
 "0a0a40000220200002212100002224010122240202222202022324030320200405202003032121040521210303222203032324040422220404232405052222050523240000252601012526020225260303252503032626000027270101272702022727030327270404252504042626040427270505252505052626000028280101282802022828000029290606202006062122060623230606242406062525060626260707202107072223070724240707252508082020080821220808232308082424090920210909222209092323090924240a0a20210a0a22220a0a23230b0b20200b0b21210b0b22220c0c20200d0d20200e0e20200c0c21210c0c22220d0d2121",
 "0505400c0d40420e0e40430f0f4043101040441113404211134344141540441115454816184043191b4043161b444516184647191b4647161b4848171b494a1c2040431c2044441c1d45481e204548212340432123444624254046212547481c1e49491f2349491c1f4a4a20234a4a2425494a1c254b4b20254c4d21254e4f262740442627454828294044282945482a2b40442c2e40442a2e45472a2e48482627494a26274b4f2829494f2a2c494a2d2e494a2a2b4b4f2c2e4b4f2f31404332344043353540432f324446333544462f32474833344748353547482f30494b3133494b3435494a363640493739404437394545373946483a3c40433a3c44463d3f4044",
 "050a4000041d29050a1f290b101b230b102429000a2a2f0b102a2f0a1030330b1034370c10383e11151623161813231118242a11182b2f1114303a11143b421518303c15183d4619210015192116212223002124260021191f222820262228191e29301f26293019203138212631381921393e2226393e191f3f4320263f431920444821264449272b0010272b11212c3400152c341621272c22282d342228272e29302f342930272d3136272d373e2e3431372e34383e272e3f442f343f442734454627324749353c1322353c2329353c2a30353c3136353c373c35373d46383c3d433d421c233d42242a4348202a494f202a3d422b30434c2b303d4331373d41383e",
 "0505400c0d40400c0d41410d0d42420e0e40400e0e41410e0e42430f0f40400f0f41410f0f4243161840421618434419204041191c42441d204244212440422124434425274042252743442828404329294043282944442a2a40442b2b40442c2c40442d2e40442f314044323940413238424232374344161d45461e234546242745461b2347471c2348481c23494924254749262747491c224a4a22224b4c23234a4c24244a4c25254a4c26274a4a26274b4b26274c4c282945462a3345452a2d46462e334646282c47472d334747282948492a2b48492c3248482c2f494928294a4a2a2a4a4a2b2c4a4a2d2d4a4a28284b4b292a4b4b2b2d4b4b282a4c4f2b2d4c4f",
 "050a4000051d240005252d060b2028060b292f0c0e1d250f121c250c12262b0c122c2f131d1923131d24271318282f191d282f1e221024232610241e22252f2326252f0a103034111a30340b1a35360c1a37390d123a3e131a3a3e111a3f41131a42461b2030351b20363d212630362126373d1b263e401b2641441b21454922264549272d0018272e1923272e2428272e292f2f331927343920272f39282b2f392c2f3a4120233a41242742482027494f20273a3e282f3f41282f4246282f474f282d272c30362d323036272c373e2d32373e272c3f46272c47492d323f442d324548333930363339373d33353e4636393e453a3b30423c3d30403e3f303d4043303b",
 "0505400c0c40400d0d40400c0c41410d0d41410e0e40400f0f40402727404028284040292a40402b2b40402c2d40400e0e41410f0f4141282b41412c2d41410d0d42420e0e42420e0e43430f0f4242282942422a2a42422b2d42420f0f434328284344292943442a2a43442b2b43432c2d43432b2b44442c2d444428284545292a454528284646292946462a2a464628284747292947472a2a4747282848482828494928284a4a292948482929494929294a4a2a2a48482a2a49492a2a4a4a2b2b45452b2b46462b2b47472c2c45452c2c46462c2c47472d2d45452d2d46462d2d47472b2b48482c2c48482d2d48482b2b49492b2b4a4a2c2c49492c2c4a4a2d2d4949",
 "050a4000091d21000a22260009272e0a0a27320b0e1d230b0e242b0b0e2c320b0e333c0f121c250f12262e0f102f3e11122f4113142034151620341314354215163544171a20291b1e2029171b2a351c1e2a35171a36401b1e3640171a41461b1e41481f2620241f26252b1f222c3723262c371f223842232638421f25434926264349272f1723272f2427303a2023303a2427272c28302d30283031362830373a28303b4120233b41242742482027494f20273b44282b454f282b3b4a2c2d3b452e30272a313b2b2e313b2f32313b3336313b373e31353f433135374236383740393b272b3c432c2f3c43272a44492b2f444930333c4834353c46363f3c3e363c3f45",
 "05050d0c0c40400d0d40400c0c41410d0d41410d0d42420e0e40400e0e41410e0e42420e0e43430f0f40400f0f41410f0f42420f0f4343",
 "050a4000091d21000922260a101c220a1023260009272e0a0a27300b10272b0b102c30111b2023111b24271c2520231c25242711152830161b28301c1f283020252830262a2026262a27302b2f20272b2f2830303a2024303a252930352a30363a2a303b4120233b41242742482027494f20273b44282b454f282b3b4a2c2d3b452e300a0e31350f1631350b1636380d16393b171e3136171e373b1f22313b2326313b0e143c40151d3c40121d4143161d44481e263c3f1e2640431e25444926264449272a313b2b2e313b2f32313b3336313b373e31353f433135374236383740393b272b3c432c2f3c43272a44492b2f444930333c4834353c46363f3c3e363c3f45",
 "00054012154040131541411617404016174141181940411a2040401a20414121234041242a4040242a41412b2c40412d2f40402d2f4141303340411416424217184243191b4242191b43431c1e42421c1e43431f2142421f21434322264242222343432426434327284243292a42432b2b42432c2e42422c2e43432f314242191d44451e1f444520204445212244452323444521234646212347482222494a2323494c24264445242646472426484a24244b4d25264b4d24264e4f27284445292b4445272b46472c2d44452c2e46462c2e47472729484a2a2c484a2d2e484a2f30484a272f4b4b272f4c4c30314b4c27294d4f2a2b4d4f2c2d4d4f2e2f4d4f30324d4f",
 "000a4025260000262601022727000127270204282900022a2a00022b2c0002282c0303282c0404282a0505282a0606292907082a2a07092b2b05082b2b090b2c2c05092c2c0a0c2d2f00012d2f02042d2f05072d2d080a2e2f080a303300043033050a2d2e0b0c2d2d0d0e2e2e0d0e2e2e0f0f2f330b0d2f330e0f2f331011303312153435020734350810343b111334361418373b141a393f1b2040412020404121224242202243432020444920204a4f202043482121494f212143472222484f2222434423244545232446472324484a23244647252648482526494925274a4a25274b4d23244b4d25264b4d27274b4d28284d4d29294e4e23284f4f23284e4f292a",
 "050a40000b2023000b24280007292d080b29310c1220230c1224280c12292d0c122e31131d2024131d25281e2620231e26242813162931171c29311d202931212629310a1432350b1436380d11394012143942151a3237151a383d15173e45181a3e461b2032381b20393e212632372126383e1b203f4421263f441b21454922264549272b20272c302027313b2023313b2427272d28302e31283032372830383b28303c4220233c42242743482027494f20273c42282d3c422e3043472830484f282d272a313b2b2e313b2f32313b3336313b373e31353f433135374236383740393b272b3c432c2f3c43272a44492b2f444930333c4834353c46363f3c3e363c3f45",
 "000540121540401315414216164042171b404017184141191b414117184243191942431a1b42421a1b43431c2040401c2041411c1d42421c1d43431e2042421e2043432121404222234042242640412426424227284042212143432224434325284343292c4040292c41412d2f40402d2f4141292a42432b2b42432c2f42422c2e4343191d44451e1f444520204445212244452323444521234646212347482222494a2323494c24264445242646472426484a24244b4d25264b4d24264e4f27284446292b444627284749292b474927284a4c292b4a4c27294d4f2a2b4d4f2c2c44462d2d44462c2d47482c2d494c2e2e46482e2e494c2f2f484c2c2d4d4f2e2f4d4f",
 "000a4025260000262601022727000127270204282900022a2b0002282b0303282b040428290505282906072a2b05062a2b0707292a08092b2b08092b2b0a0b2c2c00042c2c05092d2d00042d2d05092e2e00042e2e05092f2f00042f2f05092c2c0a0a2c2c0b0c2d2d0a0c2e2f0a0c2d2d0d0e2e2e0d0e2e2e0f0f2f2f0d0d2f2f0e103f41202042422020404021214141212242422122434520214345222243452323464a2020464a2121464a2222464a23234b4f20204b4f21214b4f22224b4f23234445242446462425474724244747252648482425494a2425484926274a4a26274b4b24274c4c24274d4f24254d4f26274b4d28284e4f28284d4e29294f4f292a",
 "00054024244040252640402426414127284041292a40412b2b40412c2c40402c2c41412d2d40402d2d41412e2e40402e2e41412f2f40402f2f4141242642422a2a42422a2a43432a2a44452a2a46482a2a494b2a2a4c4e2a2a4f4f2b2b42422b2b43432b2b44452b2b46482b2b494b2b2b4c4e2b2b4f4f2c2c42422c2c43432d2d42422d2d43432e2e42422e2e43432f2f42422c2c44442c2c45452d2d44442d2d45452c2c46462d2d46462c2c47472d2d47472e2e46462e2e47472c2c48482d2d48482e2e48482f2f48482c2d49492e2e49492f2f49492c2c4a4c2d2d4a4c2e2e4a4a2e2e4b4c2f2f4a4a2f2f4b4b2f2f4c4c2c2c4d4f2d2d4d4f2e2e4d4f2f2f4d4f",
 "000a402a2e00022a2e03052a2a06092b2b06092c2e06092b2e0a0a2b2e0b0b2c2d0c0c2d2d0d0e2e2e0c0f2f2f000d2f2f0e103f3f2020404020214142202041412121414122224242212142422222434420214546202143432222444622224747202248482022494920224a4a20224b4b20224c4c20224d4d20224e4e20224f4f2022434323234444232445452323454524244646232447472324484a2323484a242446462525474725264848252649492525494926274a4a25264a4a27274b4d23234b4d24244b4d25254b4d26264b4b27274c4d27274b4b28284c4c28284d4d28284d4d29294e4e23264e4e27284f4f23254f4f26284e4e29294f4f29294f4f2a2a",
 "000a403f3f202040402020414120204242202040402121414121214141222242422121424222224345202043452121434322224445222243432323444423234545232346472020484a202046472121484a212146472222484a222246472323484a23234b4c20204d4f20204b4c21214d4e21214f4f21214b4c22224d4f22224b4c23234d4f23234444242445452424464624244646252547472424474725254747262648482425494924254a4a24254848262649492626494927274a4a26264a4a27274b4b24264b4b27274c4c24264c4c27274d4f24244d4f25254d4f26264d4f27274b4b28284c4c28284d4d28284e4f28284d4d29294e4e29294f4f29294f4f2a2a",
 "050a400a0f202810132028141b2024141b25280a13292d141b292d0a122e32131b2e320b1333380d13393c141b3337141b383c0f143d4215163d44171b3d42171b43471c2220251c22262a1c1e2b351f222b351c22363a1c223b401c2241451c224649232920252329262c23292d342329353a23253b4326293b4323254449262944492a3320232a332427343c2023343c24272a2f282f3033282f343c282b343c2c2f3d3f2026404320263d43272c3d432d2f4446202e4749202d4a4f20264a4f272c2a2e30362f3430362a2f373d3034373d2a2e3e442a2e45492f313e4832343e47353d3034353d35393e4330343e423539353b3a3e3c403a3e35373f46383c3f43",
 "050a401012202813172028181c20281d2020282128202321282428292c20282d3020283138202331382428393f2023393f242840462023474f202340462428474f24281016292c10162d32171e292d171e2e321f22293223272932282d29322e3029323137292d383e292d31382e32393e2e323f42292d3f422e3243472932484f292d101533381015393c161c3337161c383c10143d4215163d4417193d461a1c3d471d223339232733391d273a3d1d273e401d214145222741451d25464926274649282a333f2b2d333f2e3333392e333a3f282c4045282c46492d304048313340473439333934393a3d34393e41343942463a3e33393f4233393a403a3c3a3e3d42",
 "050a4010162025171d20251016262b171d262b1e2620261e26272b272f2026272f272b10142c3815192c381a212c311a21323822282c3122283238292f2c32292f33381015393c1621393c10133d3f14213d3f1114404215214042151c4344171c45471d214349222f393d222f3e40222f41442225454926274549282b45492c2f45493033202a30332b353437202d34372e35383f2022383f2328383b29353c3f2935303136483233364734363646373f3639373f3a3c373e3d3f373c404440432023404324264041272c4243272c40432d2d40412e3142432e31404332344042353b444620264446272e474920264749272d4a4a20264b4f20264a4e272c4f4f2729",
 "050a40131523321a1e242c1a1e2d351f1f24362024242d20242e38252d2529252d2a2c3436252c3a3d212b3a3c2c2c252c2d2f252c3033252934392d3c2d3640402023404024254040262b40402c2e41412124414125284141292b41412c2e40402f3141412f314040323341413233404134344041353540413636404137384040393b42442122424423244546202145462224424325274243282a444625274446282a42432b2d44462b2c44462d2d42432e2f44452e2e42433031424332364747202648482026494920264a4a20264747272d4848272d4949272c4a4a272c4b4f20214b4f22234b4d24264e4f24264b4e27284b4e29294b4e2a2a4b4c2b2b4f4f2729",
 "050a40404020224143212240412323424323234040242641412426424324264040272b414127274141282b40412c2c4243272942422a2c43432a2c40412d2d42432d2d40402e3141412e2f4141303142422e2f43432e2f42433031404032334040343441433232414233344040353641423536404137384040393b4445212146462021444622224446232444462526444627284446292b44442c2e45452c2e46462c2d474920204749212147492223474924264749272947492a2b47472c2d48492c2d4a4a20264b4f20204b4f21214b4f22224b4f23234b4c24264d4d24264e4f24264a4e27274a4e28284a4e29294a4c2a2a4d4e2a2a4a4a2b2c4b4c2b2b4f4f2729",
 "050a404040202240402323404024244142212341422424434322244445222440402525404026264141252541412626424525254245262640402727404028284040292940402a2b41412727414128284141292941412a2a41412b2b42422727424228284242292942422a2a42422b2b434327284343292b4444272b4545272b40402c2c41412c2c42422c2c43432c2c44452c2c40402d2d41412d2d42422d2d43432d2d44452d2d40402e2f4040303041412e2e41412f2f4141303042422e2f4242303043452e3040403131404032324040333341413131424331314141323342433233404034344040353541423434414235354042363640413737404138384040393b",
}
local fullVariants={
 {1,2,3,4,5,6,7,8,9,10},
 {11,12,3,4,5,6,7,8,9,10},
 {11,13,3,4,5,6,7,8,9,10},
 {11,14,3,4,5,6,7,8,9,10},
 {11,15,3,4,5,6,7,8,9,10},
 {11,16,3,4,5,6,7,8,9,10},
 {11,17,18,4,5,6,7,8,9,10},
 {11,19,18,4,5,6,7,8,9,10},
 {11,19,20,21,5,6,7,8,9,10},
 {11,19,22,23,5,6,7,8,9,10},
 {11,24,25,26,5,27,7,8,9,10},
 {11,24,28,5,27,7,8,9,10},
 {11,29,28,30,31,7,8,9,10},
 {11,32,28,33,34,7,8,9,10},
 {11,35,28,36,37,7,8,9,10},
 {11,38,28,39,37,7,8,9,10},
 {40,28,41,42,43,8,9,10},
 {44,28,41,42,45,8,9,10},
 {46,28,41,42,47,8,9,10},
 {28,41,42,48,8,9,10},
 {28,41,42,49,8,9,10},
 {28,41,42,50,8,9,10},
 {28,41,42,51,8,9,10},
 {28,52,53,54,8,9,10},
 {28,55,56,8,9,10},
 {28,57,58,8,9,10},
 {28,59,58,8,9,10},
 {28,60,58,8,9,10},
 {28,61,58,8,9,10},
 {28,62,58,8,9,10},
 {28,63,58,8,9,10},
 {64,65,58,8,9,10},
 {66,67,58,8,9,10},
 {68,69,58,8,9,10},
 {68,70,58,8,9,10},
 {68,71,58,8,9,10},
 {72,71,58,8,9,10},
 {73,71,58,8,9,10},
 {74,71,58,8,9,10},
 {75,71,58,8,9,76},
 {77,71,58,8,9,78},
 {79,80,58,8,81,82},
 {80,58,8,81,83},
 {84,58,8,85,83},
 {86,58,8,87,83},
 {88,58,8,89,83},
 {90,58,8,91,83},
 {92,93,94,83},
 {95,96,94,83},
 {97,98,94,83},
 {99,94,83},
 {100,83},
 {101,83},
 {102,83},
 {103,83},
 {104,83},
 {105},
 {},
}

function G.activateFull(cutoff)
 assert(#G.jobs==G.legacyJobs,"Full plan already installed")
 for _,key in ipairs(assert(fullVariants[cutoff],"Invalid full-plan cutoff"))do
  local s=fullLayouts[key];local function byte(i)return tonumber(s:sub(2*i-1,2*i),16)end
  local rects={};for i=1,64 do
   if i<=byte(3)then local p=4+(i-1)*4;rects[i]={1,byte(p),byte(p+1),byte(p+2),byte(p+3)}else rects[i]=false end
  end
  G.appendFull(byte(1),byte(2),rects)
 end
end
function G.workerFull(index)
 local p={}
 for j=G.legacyJobs+1,#G.jobs do local w=G.jobs[j];p[#p+1]={cx=w.cx,cz=w.cz,rect=G.rect64[j][index] or false}end
 return p
end
return G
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
local A={...};local cmd=A[1]or"help";local base="luna_group_host_state"
local REMOTE="eclipse.luna.builder.group.remote.v1"
local S=C.load(base)
local function help()
 print("luna_group_host setup GATHERED")
 print("luna_group_host positions | status | run")
 print("luna_group_host remote POCKET_ID | remote off")
 print("luna_group_host parkheight Y | updateworkers | labelworkers")
 print("luna_group_host expand 8-or-17 new IDs")
 print("luna_group_host expand64 FIRST_NEW_ID LAST_NEW_ID")
 print("luna_group_host adddocks16 CHEST9 ... CHEST16 (east)")
 print("luna_group_host autoalign on|off")
 print("luna_group_host docks CHEST2 CHEST3 CHEST4 | docks")
 print("luna_group_host adddocks CHEST5 CHEST6 CHEST7 CHEST8")
 print("S=start/resume, P=pause, D=return to depot, 1-8=details")
end
if cmd=="help"then help();return end
if cmd=="setup"then
 assert(not S,"Group already configured; preserve checkpoints")
 assert(A[2]=="GATHERED","Pause and stop old fleet; gather all eight at parks before confirming")
 local old=assert(C.load("luna_fleet_host_state"),"Existing fleet configuration required")
 assert(old.count==8 and old.prefix==G.prefix and old.parkBase,"Requires configured eight-worker compact Fleet")
 assert(old.origin.x%16==G.modX and old.origin.z%16==G.modZ and old.origin.y+74<=255,"Origin incompatible with generated group blueprint")
 assert(M.inventory(old.pickup,true),"Shared dock unavailable")
 local parks={};for i=1,8 do parks[i]=F.park(old.origin,8,i,old.parkBase)end
 S={seq=0,ids=old.ids,origin=old.origin,dock=old.dock,parks=parks,prefix=old.prefix,pickup=old.pickup,sources=old.sources,
 ready={},acks={},lastReleased={},reports={},progress={},job=1,step=1,serial=1,active=false,complete=false,balanceFrom=1}
 C.save(base,S);C.save(base,S)
 print("3x3 group configured; old fleet state preserved. Use positions.");return
end
assert(S,"Run group setup GATHERED first")
if cmd=="expand"then
 assert(#S.ids==8 and not S.expandFrom,"Fleet already expanded")
 assert(#A==9 or #A==18,"Enter eight or seventeen NEW Turtle IDs (16 or 25 total)")
 local added=#A-1;local total=8+added
 assert(not S.active and not S.complete and S.job<=#G.jobs,"Pause at depot before expanding")
 assert(S.step==1 and not S.lease and not S.supply and not next(S.acks)and not S.relocating and not S.parkHeightRequest,"Finish current wave and return to depot; need next LOAD before expansion")
 assert(S.balanceFrom and S.job>=S.balanceFrom,"Finish legacy wave before expansion")
 assert(S.origin.y+66+total<=255,"Insufficient height for separated flight lanes")
 local ids,used,parks={},{},{}
 for i,id in ipairs(S.ids)do
  used[id]=true
  assert(S.ready[id]~=nil,"Existing worker not registered: "..id)
  assert((S.lastReleased[id]or 0)<S.serial,"Current LOAD already partially committed")
  local p=S.parks[i];local a=S.parks[1]
  assert(p.x==a.x+2*((i-1)%2)and p.z==a.z+2*math.floor((i-1)/2)and p.y==a.y,"Need compact existing depot layout")
 end
 used[os.getComputerID()]=true;if S.remote then used[S.remote.id]=true end
 local a=S.parks[1]
 for i=1,added do
  local id=C.integer(A[i+1]);assert(id and id>=0 and not used[id],"Invalid or duplicate new ID "..tostring(A[i+1]))
  used[id]=true;ids[i]=id
  local bank=math.floor((i-1)/8)+1;local j=(i-1)%8
  parks[i]={x=a.x+4*bank+2*(j%2),y=a.y,z=a.z+2*math.floor(j/2)}
  assert(math.floor(parks[i].x/16)==math.floor(a.x/16)and math.floor(parks[i].z/16)==math.floor(a.z/16),"New parks must remain in loaded depot chunk")
 end
 S.expandFrom=S.job;S.autoAlign=true
 for i=1,added do S.ids[#S.ids+1]=ids[i];S.parks[#S.parks+1]=parks[i]end
 S.controlRev=(S.controlRev or 0)+1
 C.save(base,S);C.save(base,S)
 print("Expanded to "..total.." from wave "..S.expandFrom.."; existing progress retained.")
 for i=9,total do print(S.ids[i].." => "..C.pos(S.parks[i]))end
 print("Run host, then setup HOST_ID NEW on each new Turtle.")
 return
end
local function boundary()
 assert(not S.active and not S.complete and S.step==1 and not S.relocating and not S.parkHeightRequest and not S.depotRequested and not S.lease and not S.supply and not next(S.acks)and not next(S.dockLeases or {}),"Return all workers to depot; need paused next LOAD with no leases")
 for i,id in ipairs(S.ids)do
  assert((S.lastReleased[id]or 0)<S.serial,"Current LOAD partially committed; finish current wave")
  assert(S.ready[id]~=nil and S.reports[id] and S.reports[id].pos and C.pos(S.reports[id].pos)==C.pos(S.parks[i]),"Worker not confirmed at park: "..id)
 end
end
if cmd=="adddocks16"then
 assert(#A==9,"Usage: adddocks16 CHEST9 ... CHEST16 (X+5 through X+12)")
 assert(S.docks and #S.docks==8,"Configure the original eight docks first")
 boundary()
 local a=S.parks[1];assert(a.x==S.dock.x and a.z==S.dock.z-8 and a.y>=S.dock.y+2 and a.y+17<=S.origin.y+64,"Unsupported depot geometry")
 local seen={};local docks={}
 for i=1,16 do
  local name=i<=8 and S.docks[i].pickup or A[i-7]
  local x=S.dock.x+(i<=4 and 1-i or i-4)
  assert(not seen[name],"Duplicate chest")
  assert(M.inventory(name,true)and peripheral.call(name,"size")>=32,"Dock inventory unavailable or too small: "..name)
  assert(not M.condenser(name),"A condenser cannot be a dock")
  if i<=8 then assert(S.docks[i].pos.x==x and S.docks[i].pos.y==S.dock.y and S.docks[i].pos.z==S.dock.z,"Original dock coordinates changed")end
  seen[name]=true;docks[i]={pickup=name,pos={x=x,y=S.dock.y,z=S.dock.z}}
 end
 for i=2,16 do S.sources[docks[i].pickup]=nil end
 S.docks=docks;S.dockLeases={};C.save(base,S);C.save(base,S)
 print("16 docks configured; FastPipeline enabled. Existing progress retained.");return
end
if cmd=="expand64"then
 assert(#S.ids==25 and not S.expand64From,"Requires existing 25-worker fleet")
 assert(S.docks and #S.docks==16,"Configure all 16 docks first (adddocks16)")
 boundary()
 assert(S.origin.y+94<=255,"Insufficient height for 64-worker holding plane")
 local a=S.parks[1];assert(a.x==S.origin.x-4 and a.z==S.origin.z-8 and a.y==166,"Unsupported 64-worker depot geometry")
 local used,occupied,new={},{},{}
 for i,id in ipairs(S.ids)do
  used[id]=true;local p=S.parks[i];assert(p.y==a.y and p.x>=a.x-18 and p.x<=a.x+12 and (p.x-a.x)%2==0 and p.z>=a.z and p.z<=a.z+6 and (p.z-a.z)%2==0,"Invalid existing park")
  assert(not occupied[C.pos(p)],"Duplicate park");occupied[C.pos(p)]=true
 end
 used[os.getComputerID()]=true;if S.remote then used[S.remote.id]=true end
 if #A==3 then
  local lo,hi=C.integer(A[2]),C.integer(A[3]);assert(lo and hi and hi-lo==38,"Include exactly 39 new IDs")
  for id=lo,hi do new[#new+1]=id end
 else assert(#A==40,"Enter inclusive ID range or 39 new IDs");for i=2,#A do new[#new+1]=assert(C.integer(A[i]),"Invalid ID")end end
 for _,id in ipairs(new)do assert(id>=0 and not used[id],"Invalid or duplicate ID "..id);used[id]=true end
 local parks={}
 for z=a.z,a.z+6,2 do for x=a.x-18,a.x+12,2 do
  local p={x=x,y=a.y,z=z};if not occupied[C.pos(p)]then parks[#parks+1]=p end
 end end
 assert(#parks==39,"Expected 39 free parks")
 S.expand64From=S.job;S.autoAlign=true
 for i,id in ipairs(new)do S.ids[#S.ids+1]=id;S.parks[#S.parks+1]=parks[i]end
 S.controlRev=(S.controlRev or 0)+1;C.save(base,S);C.save(base,S)
 print("64 workers enabled from wave "..S.job.."; existing progress retained.")
 print("Run host PAUSED, setup HOST_ID NEW on each added Turtle.");return
end
if cmd=="autoalign"then
 assert(not S.active,"Pause the group first")
 assert(A[2]=="on"or A[2]=="off","Usage: autoalign on|off")
 S.autoAlign=A[2]=="on";S.autoAlignPending=nil;C.save(base,S);C.save(base,S)
 print("Automatic alignment: "..tostring(S.autoAlign));return
end
if cmd=="docks"then
 if not A[2]then
  print("Dock 1: "..S.pickup.." at "..C.pos(S.dock))
  for i=2,#(S.docks or {}) do local d=S.docks and S.docks[i];if d then print("Dock "..i..": "..d.pickup.." at "..C.pos(d.pos))end end
  print(S.docks and (#S.docks.." docks enabled")or"Single dock enabled");return
 end
 assert(#A==4,"Usage: docks CHEST2 CHEST3 CHEST4 (westward from existing chest)")
 assert(not S.active and not S.complete and S.step==1 and not S.relocating and not S.parkHeightRequest and not S.depotRequested and not S.lease and not S.supply and not next(S.acks)and not next(S.dockLeases or {}),"Return all workers to depot; need paused next LOAD with no leases")
 assert(not S.docks,"Four docks already configured; inspect using docks")
 local a=S.parks[1];assert(a.x==S.dock.x and a.z==S.dock.z-8 and a.y>=S.dock.y+2 and a.y+5<=S.origin.y+64,"Unsupported park geometry for four docks")
 for i,id in ipairs(S.ids)do
  local p=S.parks[i];assert(p.y==a.y and p.x>=a.x and p.x<=a.x+12 and (p.x-a.x)%2==0 and p.z>=a.z and p.z<=a.z+6 and (p.z-a.z)%2==0,"Unsupported park layout")
  assert((S.lastReleased[id]or 0)<S.serial,"Current LOAD partially committed; finish current wave")
  assert(S.ready[id]~=nil and S.reports[id] and S.reports[id].pos and C.pos(S.reports[id].pos)==C.pos(p),"Worker not confirmed at park: "..id)
 end
 local seen={};local docks={}
 for i=1,4 do
  local name=i==1 and S.pickup or A[i];assert(not seen[name],"Duplicate chest")
  assert(M.inventory(name,true)and peripheral.call(name,"size")>=32,"Dock inventory unavailable or too small: "..name)
  assert(not M.condenser(name),"A condenser cannot be a dock")
  seen[name]=true;docks[i]={pickup=name,pos={x=S.dock.x-i+1,y=S.dock.y,z=S.dock.z}}
 end
 for i=2,4 do S.sources[docks[i].pickup]=nil end
 S.docks=docks;S.dockLeases={};C.save(base,S);C.save(base,S)
 print("Four docks configured; existing build progress retained.")
 print("Update all workers before resuming. Run docks to inspect.");return
end
if cmd=="adddocks"then
 assert(#A==5,"Usage: adddocks CHEST5 CHEST6 CHEST7 CHEST8 (eastward from original chest)")
 assert(S.docks and #S.docks==4,"Configure four original docks first; use docks to inspect")
 assert(not S.active and not S.complete and S.step==1 and not S.relocating and not S.parkHeightRequest and not S.depotRequested and not S.lease and not S.supply and not next(S.acks)and not next(S.dockLeases or {}),"Return all workers to depot; need paused next LOAD with no leases")
 local a=S.parks[1];assert(a.x==S.dock.x and a.z==S.dock.z-8 and a.y>=S.dock.y+2 and a.y+9<=S.origin.y+64,"Unsupported park geometry for eight docks")
 for i,id in ipairs(S.ids)do
  local p=S.parks[i];assert(p.y==a.y and p.x>=a.x and p.x<=a.x+12 and (p.x-a.x)%2==0 and p.z>=a.z and p.z<=a.z+6 and (p.z-a.z)%2==0,"Unsupported park layout")
  assert((S.lastReleased[id]or 0)<S.serial,"Current LOAD partially committed; finish current wave")
  assert(S.ready[id]~=nil and S.reports[id] and S.reports[id].pos and C.pos(S.reports[id].pos)==C.pos(p),"Worker not confirmed at park: "..id)
 end
 local seen={};local docks={}
 for i=1,8 do
  local name=i<=4 and S.docks[i].pickup or A[i-3]
  assert(not seen[name],"Duplicate chest")
  assert(M.inventory(name,true)and peripheral.call(name,"size")>=32,"Dock inventory unavailable or too small: "..name)
  assert(not M.condenser(name),"A condenser cannot be a dock")
  local x=S.dock.x+(i<=4 and 1-i or i-4);seen[name]=true
  if i<=4 then assert(S.docks[i].pos.x==x and S.docks[i].pos.y==S.dock.y and S.docks[i].pos.z==S.dock.z,"Original dock coordinates changed")end
  docks[i]={pickup=name,pos={x=x,y=S.dock.y,z=S.dock.z}}
 end
 for i=2,8 do S.sources[docks[i].pickup]=nil end
 S.docks=docks;S.dockLeases={};C.save(base,S);C.save(base,S)
 print("Eight docks configured; existing build progress retained. FastPipeline enabled.")
 print("Update all workers before resuming. Run docks to inspect.");return
end
if cmd=="parkheight"then
 assert(not S.docks,"Park height is fixed with four docks")
 assert(not S.active,"Pause the group first")
 local y=C.integer(A[2]);assert(y and y>=S.dock.y+2 and y<=S.origin.y+64,"Park Y must be above dock and below flight plane")
 assert(not S.relocating,"Park relocation already in progress")
 if y==S.parks[1].y then print("Parks are already at Y"..y);return end
 S.parkHeightRequest=y;C.save(base,S);C.save(base,S)
 print("Park relocation to Y"..y.." queued for next safe group park barrier")
 return
end
if cmd=="updateworkers"then
 assert(not S.active,"Pause the group before updating")
 C.modem()
 local data,hash=U.download(U.url,C);local size=#data;data=nil
 local nonce=tostring(os.getComputerID())..":"..tostring(os.epoch and os.epoch("utc")or os.clock())
 local pending={};for _,id in ipairs(S.ids)do pending[id]=true end
 local deadline=os.clock()+math.max(120,#S.ids*5);local last=-100
 while next(pending)and os.clock()<deadline do
  if os.clock()-last>=7 then for id in pairs(pending)do rednet.send(id,{kind="command",action="update",nonce=nonce,url=U.url,hash=hash,size=size},C.proto)end;last=os.clock()end
  local id,m=rednet.receive(C.proto,1)
  if pending[id]and type(m)=="table"and m.kind=="update_reply"and m.nonce==nonce then
   if m.status~="WORKING"then print(id..": "..tostring(m.status).." "..tostring(m.detail or""));pending[id]=nil end
  end
 end
 for id in pairs(pending)do print(id..": OFFLINE / no acknowledgement")end
 print("Update finished; keep group paused until workers report ready")
 return
end
if cmd=="labelworkers"then
 assert(not S.active,"Pause the group before labelling")
 C.modem()
 local nonce=tostring(os.getComputerID())..":label:"..tostring(os.epoch and os.epoch("utc")or os.clock())
 local pending={};for _,id in ipairs(S.ids)do pending[id]=true end
 local deadline=os.clock()+math.max(35,#S.ids*2);local last=-100;local successful,failed=0,0
 while next(pending)and os.clock()<deadline do
  if os.clock()-last>=4 then
   for id in pairs(pending)do rednet.send(id,{kind="command",action="label",nonce=nonce},C.proto)end
   last=os.clock()
  end
  local id,m=rednet.receive(C.proto,1)
  if pending[id]and type(m)=="table"and m.kind=="label_reply"and m.nonce==nonce then
   local expected="Eclipse-Luna-"..id
   if m.status=="OK"and m.label==expected then
    successful=successful+1;print(id..": "..expected)
   else failed=failed+1;print(id..": ERROR "..tostring(m.detail or "Label not verified"))end
   pending[id]=nil
  end
 end
 for id in pairs(pending)do failed=failed+1;print(id..": OFFLINE / no acknowledgement")end
 print("Labels verified: "..successful.."/"..#S.ids)
 if failed>0 then print("Run labelworkers again when remaining workers are online.")end
 return
end
local function indexOf(id)for i,n in ipairs(S.ids)do if id==n then return i end end end
local function positions()for i,id in ipairs(S.ids)do print(id.." => "..C.pos(S.parks[i]))end;print("Dock: "..C.pos(S.dock))end
if cmd=="positions"then positions();return end
if cmd=="status"then
 local report={};for k,v in pairs(S)do report[k]=v end
 if S.remote then report.remote={id=S.remote.id,lastNonce=S.remote.lastNonce}end
 print(C.serialize(report));return
end
if cmd=="remote"then
 if A[2]=="off"then S.remote=nil;C.save(base,S);C.save(base,S);print("Remote access disabled");return end
 local id=C.integer(A[2]);assert(id and id>=0 and id~=os.getComputerID()and not indexOf(id),"Enter Advanced Ender Pocket Computer ID")
 local seed=(os.epoch and os.epoch("utc")or math.floor(os.clock()*1000)+os.getComputerID())%2147483647
 math.randomseed(seed);local key=string.format("%08d",math.random(0,99999999))
 S.remote={id=id,key=key,lastNonce=0};C.save(base,S);C.save(base,S)
 print("Pocket ID: "..id);print("Pairing code: "..key);print("Keep this code private; enter it on your pocket.");return
end
assert(cmd=="run","Unknown command")
C.modem()
local function persist()C.save(base,S);C.save(base,S)end
-- Keep the in-flight legacy wave and its manifests/cursors unchanged.
-- On migration, enable new rectangles only at the next wave boundary.
if S.balanceFrom==nil then S.balanceFrom=S.job+1;persist()end
if S.controlRev==nil then S.controlRev=0;persist()end
if S.autoAlign==nil then S.autoAlign=true;persist()end
-- Return to fixed individual flight lanes. Preserve the previous row
-- schedule for any already-started flight/build wave and switch only
-- at LOAD, whose first phase and cargo manifests are identical.
-- Retain rowsFrom for compatibility with workers' saved checkpoints.
if not S.directFrom then
 S.directFrom=(S.rowsFrom and S.job>=S.rowsFrom and (S.step~=1 or S.relocating))and S.job+1 or S.job
 persist()
end
-- Never change an already started wave's serial/phase schedule. A
-- fully untouched LOAD boundary can switch now; otherwise finish it
-- with the exact legacy cohort schedule and switch on the next wave.
if S.expand64From and not S.parallel64From then
 local untouched=S.step==1 and not S.relocating and not S.lease and not S.supply and not next(S.dockLeases or {})and not next(S.acks)
 for _,id in ipairs(S.ids)do if (S.lastReleased[id]or 0)>=S.serial then untouched=false end end
 S.parallel64From=untouched and S.job or S.job+1;persist()
end
-- A merged cruise changes phase serials, so start at the next untouched
-- LOAD, never change the meaning of an already committed phase.
if S.expand64From and not S.paceFrom then
 local untouched=S.step==1 and not S.relocating and not S.lease and not S.supply
  and not next(S.dockLeases or {})and not next(S.acks)
 for _,id in ipairs(S.ids)do if (S.lastReleased[id]or 0)>=S.serial then untouched=false end end
 S.paceFrom=untouched and S.job or S.job+1;persist()
end
-- Separate inbound/outbound altitude pairs are introduced only at a
-- safe LOAD boundary, never while an old single-lane dock trip is active.
if S.docks and #S.docks==16 and not S.handoffFrom then
 local untouched=S.step==1 and not S.relocating and not S.lease and not S.supply
  and not next(S.dockLeases or {}) and not next(S.acks)
 for _,id in ipairs(S.ids)do if (S.lastReleased[id]or 0)>=S.serial then untouched=false end end
 S.handoffFrom=untouched and S.job or S.job+1;persist()
end
S.returnLeases=S.returnLeases or {};S.lastReturned=S.lastReturned or {}
if S.expand64From and not S.fullFrom and not S.complete and S.job<G.legacyJobs then
 S.fullFrom=S.job+1;persist()
end
if S.fullFrom then G.activateFull(S.fullFrom)end
-- Never change an already started wave; enable independent return only
-- for a future full-load 5x5 wave. Its BUILD phase includes return and refill.
if S.fullFrom and S.docks and #S.docks==16 and not S.earlyFrom and not S.complete then
 S.earlyFrom=math.max(G.legacyJobs+1,S.job+1);persist()
end
S.earlyFlights=S.earlyFlights or {};S.earlyParked=S.earlyParked or {};S.earlyPrepared=S.earlyPrepared or {}
local function earlyEnabled()return S.earlyFrom and S.job>=S.earlyFrom and(not S.earlyStopFrom or S.job<S.earlyStopFrom)and S.job<=#G.jobs and S.docks and #S.docks==16 end


local function handoffEnabled()return S.docks and #S.docks==16 and S.handoffFrom and S.job>=S.handoffFrom end
local function activeRowsFrom()
 if S.job>=S.directFrom then return nil end
 return S.rowsFrom
end
local function bumpControl()S.controlRev=S.controlRev+1 end
local function reply(id,m)
 m.controlRev=S.controlRev;m.running=S.active and not S.complete or false
 m.recallBuild=S.recallJob==S.job;m.resumeJob=S.resumeJob
 rednet.send(id,m,C.proto)
end
local function allReady()
 for _,id in ipairs(S.ids)do if S.ready[id]==nil then return false end end;return true
end
local function baseline()
 local n=S.prefix;for _,v in pairs(S.ready)do n=n+v end;return n
end
local function oldVector()
 if not allReady()then return nil end
 local v={};for i=1,8 do v[i]=S.ready[S.ids[i]]end;return v
end
local stepsCache,stepsJob
local function step()
 if S.relocating then return {kind="RELOCATE",parkY=S.relocating.y}end
 if S.recallPath then return assert(S.recallPath.steps[S.recallPath.index],"Invalid recall path")end
 if S.job>#G.jobs then return {kind="CLEANUP"}end
 if stepsJob~=S.job then stepsCache=G.steps(S.origin,S.parks,S.job,activeRowsFrom(),S.parallel64From,S.paceFrom);stepsJob=S.job end
 return stepsCache[S.step]
end
-- Return collectively again. Do not reinterpret a live independent BUILD
-- barrier: some workers may already be returning or have next-wave cargo.
-- That wave must finish under its original protocol. All later waves use
-- the existing synchronized UPBACK / RETURN / PARK convoy phases.
if not S.earlyStopFrom and not S.complete then
 local currentIndependent=earlyEnabled()and step().kind=="BUILD"
 S.earlyStopFrom=currentIndependent and S.job+1 or S.job
 persist()
end
-- Introduce staged departures only at an untouched future LOAD boundary.
-- Mid-flight workers retain the already committed phase schedule.
if #S.ids==64 and not S.stageFrom and not S.complete then
 local untouched=S.step==1 and not S.relocating and not S.recallPath and not next(S.acks)and not next(S.dockLeases or {})and not next(S.returnLeases)and not S.lease
 for _,id in ipairs(S.ids)do if (S.lastReleased[id]or 0)>=S.serial then untouched=false end end
 S.stageFrom=untouched and S.job or S.job+1;persist()
end
local function stageEnabled()
 return #S.ids==64 and S.stageFrom and S.job>=S.stageFrom and S.job<=#G.jobs and not earlyEnabled()and not S.recallPath
end
-- A coordinated recall always keeps the job number/cursors. It changes only
-- subsequent movement phases at a fully acknowledged barrier. Cruise reversal
-- uses the same axis-specific lanes and ten-block pacing as normal travel.
local function buildIndex()
 if S.recallPath or S.relocating or S.job>#G.jobs then return nil end
 step();for i,p in ipairs(stepsCache)do if p.kind=="BUILD"then return i end end
end
local function reverseCruise(p)
 if #S.ids~=64 or not S.paceFrom or S.job<S.paceFrom then return nil end
 local dx,dz,axis=0,0,"x"
 if p.kind=="MOVE64"and p.paced then dx,dz,axis=p.dx,p.dz,p.axis
 elseif p.kind=="ZLANE"then
  axis="z";local prev=stepsCache[S.step-1];if prev and prev.kind=="MOVE64"then dx,dz=prev.dx,prev.dz end
 elseif p.kind~="XLANE"then return nil end
 local path={}
 local function leg(a,x,z)
  local n=(a=="x"and x-dx or z-dz)
  if n~=0 then path[#path+1]={kind="MOVE64",axis=a,dx=x,dz=z,startDx=dx,startDz=dz,length=math.abs(n),dir=n>0 and 1 or -1,paced=true};dx,dz=x,z end
 end
 if axis=="z"then leg("z",dx,0);if dx~=0 then path[#path+1]={kind="XLANE"};leg("x",0,0)end
 else leg("x",0,0)end
 path[#path+1]={kind="PARK"};return path
end
local function finishRecall()
 S.recallPath=nil;S.recallJob=nil;S.resumeJob=S.job;S.step=1
 S.departStages=nil;S.stagedAuditSerial=nil
 if #S.ids==64 then S.stageFrom=math.min(S.stageFrom or S.job,S.job)end
 S.active=false;S.depotRequested=nil;S.waitingRegion=nil;S.autoAlignPending=nil
end
-- Automatic park audit. No flight/transfer phase is abandoned. At a parked
-- barrier all workers report live GPS before any normal work is granted.
-- A single durable move lease keeps correction paths separate.
local function parkBoundary()
 local p=step()
 return not S.complete and #S.ids==64 and not S.relocating and
  (p.kind=="LOAD" or p.kind=="CLEANUP" or (S.step==2 and S.stagedAuditSerial~=S.serial and (p.kind=="UP" or p.kind=="XLANE")))
end
local function startParkAudit()
 if parkBoundary() and S.parkAuditSerial~=S.serial then
  S.parkAuditSerial=S.serial;S.parkAudit={seen={},verified={}}
 end
end
-- On first installation, only start immediately for a never-started
-- expansion. A running legacy phase could already have unreported work;
-- it finishes normally and automatically audits at the next barrier.
if parkBoundary() and S.parkAuditSerial~=S.serial and S.step==1 and not S.active
 and S.job==S.expand64From and not allReady() and not next(S.acks)
 and not S.lease and not next(S.dockLeases or {}) and not S.supply then
 startParkAudit();persist()
end
-- Reports from an unfinished audit are safe to refresh on reboot. Retain the
-- exclusive relocation lease (if any) until the same worker verifies arrival.
if S.parkAudit then S.parkAudit.seen={};S.parkAudit.verified={} end
-- Independent returns travel strictly above the highest active build
-- detour lane (<=253), up to Y255. Reserve complete axis-aligned paths,
-- including ascent and descent, with a calibration-probe safety margin.
local function returnSegments(from,park,y,axis)
 local a={x=from.x,y=y,z=from.z};local b={x=axis=="x"and park.x or from.x,y=y,z=axis=="z"and park.z or from.z}
 local c={x=park.x,y=y,z=park.z}
 local function box(p,q)
  return{math.min(p.x,q.x)-1,math.max(p.x,q.x)+1,math.min(p.y,q.y),math.max(p.y,q.y),math.min(p.z,q.z)-1,math.max(p.z,q.z)+1}
 end
 return{box(from,a),box(a,b),box(b,c),box(c,park)}
end
local function overlaps3(a,b)
 return a[1]<=b[2]and b[1]<=a[2]and a[3]<=b[4]and b[3]<=a[4]and a[5]<=b[6]and b[5]<=a[6]
end
local function canReturn(from,park,y,axis)
 local parts=returnSegments(from,park,y,axis)
 for _,f in pairs(S.earlyFlights)do
  local other=returnSegments(f.from,f.park,f.y,f.axis)
  for _,a in ipairs(parts)do for _,b in ipairs(other)do if overlaps3(a,b)then return false end end end
 end
 return true
end
local function advance()
 for _,id in ipairs(S.ids)do if not S.acks[id]then return end end
 assert(not S.lease and not next(S.dockLeases or {})and not next(S.returnLeases)and not next(S.earlyFlights)and not S.depotSweep,"Cannot advance while a loading or return lane lease is held")
 local wasActive=S.active
 local finishedStep=step();local finished=finishedStep.kind
 local earlyFinished=finished=="BUILD"and earlyEnabled()
 local stageFinished=finished=="LOAD"and stageEnabled()
 local bi=buildIndex()
 local recall=S.recallJob==S.job
 local diversion=recall and bi and S.step<bi and reverseCruise(finishedStep)or nil
 if S.recallPath then
  if S.recallPath.index==#S.recallPath.steps then finishRecall()else S.recallPath.index=S.recallPath.index+1 end
  S.serial=S.serial+1
 elseif stageFinished and S.depotRequested then
  -- A D during loading may find some workers already above their parks.
  -- Finish each real pickup, then descend them all before pausing.
  if S.departStages and next(S.departStages.grants)then
   S.recallJob=S.job;S.recallPath={steps={{kind="PARK"}},index=1}
  else finishRecall()end
  S.serial=S.serial+1
 elseif diversion then
  S.recallPath={steps=diversion,index=1};S.serial=S.serial+1
 elseif recall and bi and S.step<bi and (finished=="ALIGN_Z"or finished=="ALIGN_TARGET"or finished=="DOWN")and not finishedStep.cohort then
  -- All workers are inside their separated rectangles or parked. Skip new
  -- construction; continue with the already planned UPBACK/return barriers.
  S.step=bi+1;S.serial=S.serial+1
 elseif recall and finished=="PARK"then
  finishRecall();S.serial=S.serial+1
 elseif S.relocating then
  for _,p in ipairs(S.parks)do p.y=S.relocating.y end
  S.relocating=nil;S.parkHeightRequest=nil;S.serial=S.serial+1
 else
  if S.job>#G.jobs then S.complete=true;S.active=false
  else
   if S.step>=#stepsCache or earlyFinished then
    if S.resumeJob==S.job then S.resumeJob=nil end
    S.job=S.job+1;S.step=1
    if earlyFinished then S.earlyParked={}end
    if S.fullFrom and S.job==S.fullFrom then S.job=G.legacyJobs+1 end
   else S.step=S.step+1 end
   S.serial=S.serial+1
  end
  if not S.complete and S.parkHeightRequest and (finished=="LOAD"or finished=="PARK")then
   S.relocating={y=S.parkHeightRequest}
  end
 end
 if stageFinished and not S.recallPath and S.active then S.stagedAuditSerial=S.serial;S.departStages=nil end
 if finished=="XLANE"and S.stagedAuditSerial and S.stagedAuditSerial<S.serial then S.stagedAuditSerial=nil end
 S.acks={}
 S.parkAudit=nil;startParkAudit()
 -- The durable depot request never abandons a load lease or partial
 -- construction cursor. Stop at the next all-worker park barrier.
 if S.depotRequested and not S.recallPath and (finished=="LOAD"or finished=="PARK"or finished=="RELOCATE"or finished=="CLEANUP"or earlyFinished)then
  S.depotRequested=nil;S.active=false
 end
 if not S.complete and not S.relocating and not S.recallPath and S.recallJob~=S.job and S.job<=#G.jobs and (G.jobs[S.job].wave==1 or (S.job>=S.balanceFrom and G.extra[S.job])) and (step().kind=="ALIGN"or step().kind=="ALIGN64_LANE"and step().cohort==1 or step().kind=="ALIGN_LANES")then
  S.active=false;S.waitingRegion=true;S.autoAlignPending=S.autoAlign or nil
 end
 if wasActive~=S.active then bumpControl()end
 persist()
end
local lastSeen,queue,queued,legacyResend={},{},{},{}
local stageNextAt=0
local function removeQueue(id)
 queued[id]=nil
 for i=#queue,1,-1 do if queue[i]==id then table.remove(queue,i)end end
end
local function dockSlot(id)
 if not S.docks then return 1 end
 local park=S.parks[indexOf(id)]
 if #S.docks==16 then return 1+(park.x-(S.parks[1].x-18))/2 end
 local row=1+math.floor((park.z-S.parks[1].z)/2)
 if #S.docks==8 and park.x>=S.parks[1].x+6 then return row+4 end
 return row
end
local function dockInfo(slot)
 if S.docks then return S.docks[slot] end
 return {pickup=S.pickup,pos=S.dock}
end
local function leaseFor(slot)if S.docks then return S.dockLeases[slot] end;return S.lease end
local function batchFor(slot)
 if S.docks then return S.dockLeases[slot] and S.dockLeases[slot].supply end
 return S.supply
end
local function setBatch(slot,batch)
 if S.docks then S.dockLeases[slot].supply=batch else S.supply=batch end
end
local function activeDockID()
 if S.docks then for i=1,#S.docks do local l=leaseFor(i);if l then return l.id end end
 elseif S.lease then return S.lease.id end
end
local function dockConfig(slot)
 if not S.docks then return S end
 local d=dockInfo(slot);local sources={}
 for n,r in pairs(S.sources)do sources[n]=r end
 -- Recycle idle dock stock, but never touch another worker's staged cargo
 -- or any slots in a dock while another worker owns its lease.
 for i=1,#S.docks do if i~=slot and not leaseFor(i)then
  local n=S.docks[i].pickup
  local ok,size=pcall(peripheral.call,n,"size")
  if ok and type(size)=="number"then sources[n]={size=size,staging=true}end
 end end
 return{pickup=d.pickup,sources=sources}
end
local function samePos(a,b)return a and b and a.x==b.x and a.y==b.y and a.z==b.z end
local function freshGPS(id,serial,pos)
 local r=S.reports[id]
 return r and r.serial==serial and lastSeen[id]and os.clock()-lastSeen[id]<10 and samePos(r.pos,pos)
end
local function freshParkGPS(id,idx,serial)return freshGPS(id,serial,S.parks[idx])end
-- Reconcile only an unfinished independent BUILD left by the old broken
-- serializer. A parked worker may have saved LOAD after an acknowledgement
-- that the host failed to save. A durable dock lease is also evidence that
-- admission already happened. Never grant a new lease from a remote GPS,
-- bypass a live flight reservation, or steal another worker's dock/lane.
local function restoreEarlyPark(id,idx,serial,allowNew)
 if not(S.active and earlyEnabled()and step().kind=="BUILD"and serial==S.serial and S.ready[id]~=nil and not S.acks[id])then return false end
 if S.earlyFlights[id]then return false end
 if S.earlyParked[id]==serial then return true end
 local slot=dockSlot(id);local l=leaseFor(slot);local r=S.returnLeases[slot]
 local existing=l and l.id==id and l.serial==serial or r and r.id==id and r.serial==serial and S.lastReleased[id]==serial
 if not existing and not(allowNew and freshParkGPS(id,idx,serial))then return false end
 S.earlyParked[id]=serial;persist();return true
end
local maxima={17160,16976,16926,16297,17479,16502,16844,16538}
local function launchReady(idx,p)
 -- Unique heights and eight-block barriers make artificial departure
 -- spacing unnecessary in direct-flight waves.
 if S.job>=S.directFrom then return true end
 if #S.ids<16 or not S.expandFrom or S.job<S.expandFrom then return true end
 if activeRowsFrom() and S.job>=activeRowsFrom() and #S.ids==25 then
  -- Ascend in groups of four. Cruise rows have independent altitude
  -- bands, so no following row can collide with its leader.
  if p.kind~="UP"then return true end
  local row=math.floor((idx-1)/4)
  if row==0 then return true end
  for i=(row-1)*4+1,row*4 do
   local id=S.ids[i];local r=S.reports[id]
   if not S.acks[id]and(not r or not r.pos or r.serial~=S.serial or not lastSeen[id]or os.clock()-lastSeen[id]>10 or r.pos.y<S.parks[i].y+4)then return false end
  end
  return true
 end
 local previous=stepsCache and stepsCache[S.step-1]
 local initialMove=p.kind=="MOVE"and previous and(previous.kind=="UP"or previous.kind=="ALIGNBACK")
 if p.kind~="UP"and not initialMove then return true end
 local returning=initialMove and previous.kind=="ALIGNBACK"
 local order
 if #S.ids==25 then order=returning and{1,2,3,4}or{3,2,1,4}
 else order=returning and{1,2}or{2,1}end
 local bank=math.floor((idx-1)/8)+1;local lead
 for n,b in ipairs(order)do if b==bank then lead=order[n-1];break end end
 if not lead then return true end
 for i=(lead-1)*8+1,math.min(lead*8,#S.ids) do
  local id=S.ids[i]
  if not S.acks[id]then
   local r=S.reports[id];local pos=r and r.pos;local start=S.parks[i]
   if not pos or r.serial~=S.serial or not lastSeen[id]or os.clock()-lastSeen[id]>10 then return false end
   if p.kind=="UP"then
    if pos.y<start.y+4 then return false end
   else
    local x,z=start.x,start.z
    if previous.kind=="ALIGNBACK"then local f=G.formation(S.origin,S.job,i);x,z=f.x,f.z end
    if math.abs(pos.x-x)+math.abs(pos.z-z)<4 then return false end
   end
  end
 end
 return true
end
-- New-worker placement is restricted to the initial, paused expansion.
-- A correctly occupied park claims its actual ID; a misplaced worker waits
-- until the host knows the other new positions before taking a free park.
local function newSetup(id,idx,m)
 local first=S.expand64From and 26 or 9
 assert(idx>=first and S.expandFrom and S.job==(S.expand64From or S.expandFrom) and S.step==1 and not S.active and not S.lease and not next(S.dockLeases or {}),"New worker setup only at paused expansion LOAD")
 assert(not S.ready[id],"Worker already registered; preserve its state")
 assert(m.newSetup==true and type(m.pos)=="table","Update this NEW worker for automatic GPS setup")
 local pos=m.pos;local a=S.parks[1]
 assert(C.integer(pos.x)and C.integer(pos.y)and C.integer(pos.z)and pos.y>=0 and pos.y<=255,"Invalid GPS position")
 local cx,cz=math.floor(pos.x/16),math.floor(pos.z/16)
 local ax,az=math.floor(a.x/16),math.floor(a.z/16)
 -- Only setup relocation may use the surrounding 5x5 chunk window.
 -- The operator must keep the actual route loaded. Park positions,
 -- single setup lease, travel heights, build allocation and docks are unchanged.
 if S.expand64From then
  assert(math.abs(cx-ax)<=2 and math.abs(cz-az)<=2,"New Turtle outside 5x5 depot setup area")
 else
  assert(cx==ax and cz==az,"Move new Turtle into the loaded depot chunks first")
 end
 S.setupSeen=S.setupSeen or {};S.setupClaims=S.setupClaims or {};S.setupArrived=S.setupArrived or {}
 if not samePos(S.setupSeen[id],pos)then S.setupSeen[id]={x=pos.x,y=pos.y,z=pos.z};persist()end
 local function free(slot)
  local other=S.ids[slot]
  return other==id or (S.ready[other]==nil and not S.setupClaims[other])
 end
 local function claim(slot)
  assert(free(slot),"Park already claimed")
  if slot~=idx then S.ids[idx],S.ids[slot]=S.ids[slot],S.ids[idx];idx=slot end
  S.setupClaims[id]=true;persist()
 end
 -- A claim already granted survives retries and server restarts.
 if S.setupClaims[id]then
  if samePos(pos,S.parks[idx])then return idx,S.setupLease==id end
  if S.setupLease~=id then
   assert(not S.setupArrived[id],"Already assigned worker was moved after setup")
   if S.setupLease then return nil,"Waiting for other relocating worker"end
   S.setupLease=id;persist()
  end
  return idx,true
 end
 for slot=first,#S.ids do
  if samePos(pos,S.parks[slot])then
   assert(free(slot),"This park belongs to a configured new worker")
   claim(slot);S.setupArrived[id]=true;persist();return idx,false
  end
 end
 -- If a Turtle is genuinely off-grid, do not fly toward a park until
 -- every unconfigured peer has reported its GPS or is already registered.
 local missing=0;for i=first,#S.ids do local peer=S.ids[i]
  if S.ready[peer]==nil and not S.setupSeen[peer]then missing=missing+1 end
 end
 if missing>0 then return nil,"Waiting for "..missing.." other NEW setup positions"end
 if S.setupLease then return nil,"Waiting for other relocating worker"end
 local best,dist
 for slot=first,#S.ids do if free(slot)then
  local q=S.parks[slot];local occupied=false
  for peer,p in pairs(S.setupSeen)do if peer~=id and samePos(p,q)then occupied=true;break end end
  if not occupied then
   local d=math.abs(pos.x-q.x)+math.abs(pos.z-q.z)+math.abs(pos.y-q.y)
   if not dist or d<dist then best,dist=slot,d end
  end
 end end
 assert(best,"No unoccupied new-worker park; check physical positions")
 claim(best);S.setupLease=id;persist();return idx,true
end
-- Credit a worker only for progress on its assigned fixed-height lane.
-- Inactive workers ACK immediately; missing reports count as zero.
local paceSerial,paceReports=nil,{}
local function cruiseProgress(p,i,pos)
 if type(pos)~="table"or not C.integer(pos.x)or not C.integer(pos.y)or not C.integer(pos.z)then return nil end
 local park=S.parks[i]
 if pos.y~=G.cruise64(S.origin,park,p.axis)then return nil end
 if p.axis=="x"and pos.z~=park.z+p.startDz or p.axis=="z"and pos.x~=park.x+p.startDx then return nil end
 local start=p.axis=="x"and park.x+p.startDx or park.z+p.startDz
 local q=p.dir*(pos[p.axis]-start)
 if q<0 or q>p.length then return nil end
 return q
end
local function cruiseLimit(id,idx,p,pos)
 if paceSerial~=S.serial then paceSerial=S.serial;paceReports={}end
 local progress=assert(cruiseProgress(p,idx,pos),"GPS outside paced cruise lane")
 local old=paceReports[id]
 if old and progress<old then return progress,progress end -- delayed earlier request gets no additional credit
 paceReports[id]=progress
 local rear=p.length
 for i,peer in ipairs(S.ids)do
  if not S.acks[peer]then
   local r=S.reports[peer]
   local observed=r and r.serial==S.serial and cruiseProgress(p,i,r.pos)or nil
   -- Status updates are dead-reckoned only after successful movement.
   -- Ignore old phase reports; after restart a lower estimate is safe.
   local n=math.max(paceReports[peer]or 0,observed or 0)
   if peer==id then n=progress end
   if n<rear then rear=n end
  end
 end
 return math.max(progress,math.min(p.length,rear+10)),rear
end
local function onMessage(id,m)
 local idx=indexOf(id);if not idx or type(m)~="table"then return end
 if m.kind=="config"then
  local move=false
  if idx>8 then
   local assigned,reason=newSetup(id,idx,m)
   if not assigned then reply(id,{kind="config_reply",status="WAIT",detail=reason});return end
   idx=assigned;move=reason
  end
  reply(id,{kind="config_reply",status="OK",index=idx,origin=S.origin,dock=S.dock,park=S.parks[idx],prefix=S.prefix,newWorker=idx>8,expandFrom=S.expandFrom,balanceFrom=S.balanceFrom,fleetSize=#S.ids,expand64From=S.expand64From,move=move});return
 elseif m.kind=="setup_arrived"then
  assert(idx>8 and S.setupClaims and S.setupClaims[id]and samePos(m.pos,S.parks[idx]),"Invalid setup arrival")
  assert(S.setupLease==id or S.setupArrived and S.setupArrived[id],"No relocation lease")
  S.setupArrived=S.setupArrived or {};S.setupArrived[id]=true
  S.setupSeen[id]={x=m.pos.x,y=m.pos.y,z=m.pos.z}
  if S.setupLease==id then S.setupLease=nil end
  persist();reply(id,{kind="setup_arrived_reply",status="OK"});return
 elseif m.kind=="ready"then
  local n=C.integer(m.oldDone);local expected=S.parks[idx]
  local parkOK=samePos(m.park,expected)or(S.relocating and m.park and m.park.x==expected.x and m.park.z==expected.z and m.park.y==S.relocating.y)
  assert(n and n>=0 and n<=(maxima[idx]or 0)and parkOK,"Invalid migration checkpoint")
  if S.ready[id]==nil then
   assert(not S.active,"Migration is already running")
   if idx>8 then
    assert(S.setupLease~=id,"Relocation not confirmed")
    S.setupClaims=S.setupClaims or {};S.setupClaims[id]=true
    S.setupSeen=S.setupSeen or {};S.setupSeen[id]={x=expected.x,y=expected.y,z=expected.z}
   end
   S.ready[id]=n;persist()
  else assert(S.ready[id]==n,"Original progress changed")end
  lastSeen[id]=os.clock();reply(id,{kind="ready_reply",status="OK"});return
 elseif m.kind=="status"then
  if S.ready[id]~=nil and type(m.done)=="number"and m.done>=0 and m.done<=135248 and type(m.seq)=="number"then
   local prior=S.reports[id]
   if not prior or m.seq>=prior.seq and m.done>=prior.done then
    S.reports[id]=m;lastSeen[id]=os.clock()
    if not prior or prior.status~=m.status or m.done-prior.done>=128 then C.save(base,S)end
   end
  end
  return
 elseif m.kind=="poll"then
  if S.complete then reply(id,{kind="poll_reply",status="COMPLETE"});return end
  if not S.active or not allReady()then reply(id,{kind="poll_reply",status="WAIT",detail="Awaiting all workers / start"});return end
  local p=step()
  if S.parkAudit then
   if S.parkAudit.verified[id] then reply(id,{kind="poll_reply",status="WAIT",detail="Other workers checking depot positions"});return end
   reply(id,{kind="poll_reply",status=m.parkFixCap==1 and "PARK_CHECK"or"WAIT",serial=S.serial,park=S.parks[idx],detail="Checking assigned depot positions"});return
  end
  if S.docks and (not (m.dockCap==3 or #S.docks<=8 and m.dockCap==2 or #S.docks==4 and m.dockCap==1))then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for "..#S.docks.." docks"});return end
  if not launchReady(idx,p)then reply(id,{kind="poll_reply",status="WAIT",detail="Waiting for front bank: 4-block spacing"});return end
  if activeRowsFrom() and S.job>=activeRowsFrom() and m.rowCap~=1 then
   reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for four-wide flight"});return
  end
  if S.expandFrom and not (m.fleetCap==64 or #S.ids<=25 and m.fleetCap==25) then
   reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for expanded fleet"});return
  end
  -- A previous-version worker may have missed the one-shot START.
  -- Resend only to a worker reporting PAUSED, not to an errored worker.
  local report=S.reports[id]
  if m.controlCap~=1 and report and report.status=="PAUSED"and os.clock()-(legacyResend[id]or -100)>=3 then
   legacyResend[id]=os.clock();reply(id,{kind="command",action="start"})
  end
  if S.job>=S.balanceFrom and S.job<=#G.jobs and m.balanceCap~=1 then
   reply(id,{kind="poll_reply",status="WAIT",detail="Update worker before balanced wave"});return
  end
  if p.kind=="RELOCATE"and m.parkCap~=2 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker before relocating parks"});return end
  if S.fullFrom and S.job>=G.legacyJobs+1 and m.fullCap~=1 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for 5x5 full-load plan"});return end
  if earlyEnabled()and m.earlyCap~=1 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for independent return"});return end
  if (S.recallJob==S.job or S.resumeJob==S.job)and m.recallCap~=1 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for checkpointed recall"});return end
  if stageEnabled()and p.kind=="LOAD"and m.stageCap~=1 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for staged departure"});return end
  local routes=S.parallel64From and S.job>=S.parallel64From and S.job<=#G.jobs and G.parallel64(S.origin,S.parks,S.job)
  if handoffEnabled()and (p.kind=="LOAD"or p.kind=="CLEANUP")and m.handoffCap~=1 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for split dock lanes"});return end
  if p.paced and m.paceCap~=1 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for paced cruise"});return end
  if routes and m.alignCap~=1 then reply(id,{kind="poll_reply",status="WAIT",detail="Update worker for parallel alignment"});return end
  local lane=routes and routes[idx]or nil
  reply(id,{kind="poll_reply",status="GO",parkFixCap=#S.ids==64 and 1 or nil,serial=S.serial,job=S.job,earlyBuild=earlyEnabled()and p.kind=="BUILD"or nil,fullFrom=S.job>G.legacyJobs and S.fullFrom or nil,fullPlan=S.job>G.legacyJobs and S.fullFrom and G.workerFull(idx)or nil,phase=p.kind,stageLoad=stageEnabled()and p.kind=="LOAD"or nil,dx=p.dx,dz=p.dz,paced=p.paced,startDx=p.startDx,startDz=p.startDz,length=p.length,paceDir=p.dir,cx=p.cx,cz=p.cz,axis=p.axis,dir=p.dir,rowsFrom=S.rowsFrom,cohort=p.cohort,parallel64From=S.parallel64From,alignY=lane and lane.y,alignX=lane and lane.x,alignZ=lane and lane.z,parkY=p.parkY,oldDone=oldVector(),balanceFrom=S.balanceFrom,expandFrom=S.expandFrom,expand64From=S.expand64From,fleetSize=#S.ids});return
 end
 if m.kind=="parkcheck"then
  local a=S.parkAudit
  local function result(status,detail)reply(id,{kind="parkcheck_reply",serial=m.serial,status=status,detail=detail,park=S.parks[idx]})end
  if not a or m.serial~=S.serial then result("WAIT","Park audit finished; poll again");return end
  if not S.active then result("WAIT","Paused by host");return end
  local q=m.pos;local p=S.parks[idx]
  assert(type(q)=="table"and C.integer(q.x)and C.integer(q.y)and C.integer(q.z),"Invalid park GPS")
  a.seen[id]={x=q.x,y=q.y,z=q.z}
  if samePos(q,p)then
   a.verified[id]=true
   if a.lease==id then a.lease=nil;persist()end
   local all=true;for _,peer in ipairs(S.ids)do if not a.verified[peer]then all=false;break end end
   if all and not a.lease then S.parkAudit=nil;persist()end
   result("OK","Park verified");return
  end
  a.verified[id]=nil
  -- Same compact depot footprint, no movement over the build. Only one
  -- correction is permitted and the assigned target must be vacant.
  local minX,maxX,minZ,maxZ=math.huge,-math.huge,math.huge,-math.huge
  for _,v in ipairs(S.parks)do minX=math.min(minX,v.x);maxX=math.max(maxX,v.x);minZ=math.min(minZ,v.z);maxZ=math.max(maxZ,v.z)end
  if q.x<minX-1 or q.x>maxX+1 or q.z<minZ-1 or q.z>maxZ+1 or q.y<S.dock.y or q.y>S.origin.y+94 then result("WAIT","Wrong park outside safe depot; inspect GPS");return end
  if a.lease and a.lease~=id then result("WAIT","Another worker correcting its park");return end
  for _,peer in ipairs(S.ids)do
   if peer~=id and not a.seen[peer]then result("WAIT","Waiting for all depot GPS positions");return end
   if peer~=id and samePos(a.seen[peer],p)then result("WAIT","Assigned park occupied; inspect worker positions");return end
  end
  if not a.lease then a.lease=id;persist()end
  result("FIX","Correcting park via safe depot lane");return
 end
 local serial=C.integer(m.serial);assert(serial and serial>=1,"Invalid phase serial")
 if S.parkAudit then
  if m.kind=="ack"and serial<S.serial then reply(id,{kind="ack_reply",serial=serial,status="OK"})end
  return
 end
 if m.kind=="stage_request"or m.kind=="stage_done"then
  local function result(status,detail,y)reply(id,{kind=m.kind.."_reply",serial=serial,status=status,detail=detail,y=y})end
  assert(stageEnabled()and step().kind=="LOAD"and serial==S.serial and S.ready[id]~=nil and not S.acks[id],"Wrong staged departure phase")
  if not S.active then result("WAIT","Paused by host");return end
  assert(S.lastReleased[id]==serial and S.lastReturned[id]==serial and not S.earlyFlights[id],"Finish dock return before staging")
  for _,l in pairs(S.dockLeases or{})do assert(l.id~=id,"Worker still owns a dock")end
  for _,l in pairs(S.returnLeases or{})do assert(l.id~=id,"Worker still owns outbound dock lane")end
  local park=S.parks[idx];local y=G.cruise64(S.origin,park,"x")
  if not S.departStages then S.departStages={serial=serial,grants={},done={}}end
  local a=S.departStages;assert(a.serial==serial,"Old staged departure checkpoint")
  if m.kind=="stage_done"then
   assert(a.grants[id]and samePos(m.pos,{x=park.x,y=y,z=park.z}),"Staged worker must reach assigned flight height")
   a.done[id]="TOP";persist();result("OK","Awaiting whole convoy",y);return
  end
  if a.grants[id]then
   assert(m.pos and m.pos.x==park.x and m.pos.z==park.z and C.integer(m.pos.y)and m.pos.y>=park.y and m.pos.y<=y,"GPS outside reserved staging column")
   persist();result("GRANTED","Resume own staging column",y);return
  end
  assert(samePos(m.pos,park),"Staging requires own GPS park")
  if not freshParkGPS(id,idx,serial)then result("WAIT","Waiting for current park GPS");return end
  if m.skip or S.depotRequested or a.done[id]=="PARK"then
   a.done[id]="PARK";persist();result("PARK","Remain parked");return
  end
  if os.clock()<stageNextAt then result("WAIT","Staging departure in order");return end
  -- Individual park columns are disjoint, and the worker has released its
  -- lower dock lane. Throttle launch grants, not the actual parallel climb.
  a.grants[id]=true;stageNextAt=os.clock()+1.5;persist();result("GRANTED","Ascend to convoy flight height",y);return
 end
 if m.kind=="early_route"or m.kind=="early_park"or m.kind=="early_ready"then
  local function result(status,detail,route)reply(id,{kind=m.kind.."_reply",serial=serial,status=status,detail=detail,route=route})end
  assert(earlyEnabled()and step().kind=="BUILD"and serial==S.serial and S.ready[id]~=nil and not S.acks[id],"Wrong independent return phase")
  if not S.active then result("WAIT","Paused by host");return end
  local park=S.parks[idx]
  if m.kind=="early_route"then
   if S.earlyParked[id]==serial then persist();result("PARKED","Already at assigned park");return end
   local saved=S.earlyFlights[id]
   if saved then
    assert(saved.serial==serial,"Wrong flight lease")
    -- Do not grant a route from RAM after a previous failed disk save.
    persist();result("GRANTED","Reserved return path",saved);return
   end
   local q=m.pos
   assert(type(q)=="table"and C.integer(q.x)and C.integer(q.y)and C.integer(q.z),"Invalid return GPS")
   if samePos(q,park)then
    S.earlyParked[id]=serial;persist();result("PARKED","Already at assigned park");return
   end
   local a,b,c,d=G.areaFor(S.origin,S.job,idx,S.balanceFrom,S.expandFrom,#S.ids,S.expand64From)
   assert(a and q.x>=a and q.x<=b and q.z>=c and q.z<=d and q.y>=S.origin.y+1 and q.y<=S.origin.y+64,"Return must start in assigned build rectangle")
   local routes=G.parallel64(S.origin,S.parks,S.job);local ceiling=253
   if routes then ceiling=S.origin.y+64;for _,lane in pairs(routes)do ceiling=math.max(ceiling,lane.y)end end
   for y=ceiling+1,255 do for _,axis in ipairs({"z","x"})do
    if canReturn(q,park,y,axis)then
     local f={serial=serial,from={x=q.x,y=q.y,z=q.z},park={x=park.x,y=park.y,z=park.z},y=y,axis=axis}
     S.earlyFlights[id]=f;persist();result("GRANTED","Reserved return path",f);return
    end
   end end
   result("WAIT","Waiting for a clear return path");return
  elseif m.kind=="early_park"then
   assert(samePos(m.pos,park),"Return must reach assigned GPS park")
   if S.earlyParked[id]~=serial then
    local f=S.earlyFlights[id]
    if f then
     assert(f.serial==serial,"Wrong return lease")
    else
     -- A resumed worker may already be parked even if the host checkpoint
     -- lacks its return lease. Require a current matching GPS status, never
     -- release a different worker's lease or grant movement from stale data.
     local r=S.reports[id]
     if not(r and r.serial==serial and lastSeen[id]and os.clock()-lastSeen[id]<10 and samePos(r.pos,park))then
      result("WAIT","Missing return lease; waiting for current park GPS");return
     end
    end
    S.earlyFlights[id]=nil;S.earlyParked[id]=serial
   end
   persist();result("OK","At depot");return
  else
   assert(samePos(m.pos,park)and m.nextJob==S.job+1,"Refill must finish at assigned park")
   assert((S.lastReleased[id]or 0)==serial and S.lastReturned[id]==serial,"Refill still has dock lease")
   if not restoreEarlyPark(id,idx,serial,true)then result("WAIT","Waiting for verified refill park GPS");return end
   S.earlyPrepared[id]=m.nextJob;persist();result("OK","Ready for next wave");return
  end
 end
 if m.kind=="skipload"then
  local p=step()
  assert(S.fullFrom and S.job>G.legacyJobs and serial==S.serial and (p.kind=="LOAD"or p.kind=="CLEANUP"or earlyEnabled()and p.kind=="BUILD"),"Not a full-plan load phase")
  if m.preloaded then assert(S.earlyPrepared[id]==S.job and (p.kind=="LOAD"or p.kind=="CLEANUP"),"No committed next-wave refill")end
  assert(S.active and S.ready[id]~=nil and samePos(m.pos,S.parks[idx]),"Empty task must stay at verified park")
  if p.kind=="BUILD"and not restoreEarlyPark(id,idx,serial,true)then reply(id,{kind="skipload_reply",serial=serial,status="WAIT",detail="Waiting for verified park GPS"});return end
  local l=leaseFor(dockSlot(id));assert(not l or l.id~=id,"Worker already has a dock lease")
  for _,lease in pairs(S.returnLeases)do assert(lease.id~=id,"Worker has a return lane lease")end
  S.lastReleased[id]=serial;S.lastReturned[id]=serial;persist()
  reply(id,{kind="skipload_reply",serial=serial,status="OK"});return
 end
 if m.kind=="ack"then
  if serial<S.serial or S.complete then reply(id,{kind="ack_reply",serial=serial,status="OK"});return end
  assert(serial==S.serial and S.ready[id]~=nil,"Invalid barrier acknowledgement")
  if (S.recallJob==S.job or S.resumeJob==S.job)and not S.acks[id]then assert(m.recallCap==1,"Update worker for checkpointed recall")end
  local p=step()
  if earlyEnabled()and p.kind=="BUILD"then assert(S.earlyParked[id]==serial and S.earlyPrepared[id]==S.job+1 and not S.earlyFlights[id],"Worker has not returned and preloaded")end
  if p.kind=="LOAD"or p.kind=="CLEANUP"then assert((S.lastReleased[id]or 0)==serial,"Dock trip not released");if handoffEnabled()then assert((S.lastReturned[id]or 0)==serial,"Return lane not released at verified park")end end
  if stageEnabled()and p.kind=="LOAD"then assert(S.departStages and S.departStages.serial==serial and S.departStages.done[id],"Departure staging not verified")end
  if not S.acks[id]then
   local count=C.integer(m.done);assert(count and count>=(S.progress[id]or 0)and count<=135248,"Invalid progress")
   S.progress[id]=count;S.acks[id]=true;persist()
  end
  advance()
  reply(id,{kind="ack_reply",serial=serial,status="OK"});return
 end
 if m.kind=="pace"then
  local function result(status,limit,detail)reply(id,{kind="pace_reply",serial=serial,status=status,limit=limit,at=m.at,detail=detail})end
  if not S.active or serial~=S.serial or S.acks[id]then result("WAIT",nil,"Paused or cruise complete");return end
  local p=step();assert(p.kind=="MOVE64"and p.paced,"No paced cruise phase")
  local limit,rear=cruiseLimit(id,idx,p,m.pos)
  result("OK",limit,"Convoy rear "..rear.." / "..p.length);return
 end
 if m.kind=="legacy_loaded"then
  local function result(status,detail,y)reply(id,{kind="legacy_loaded_reply",serial=serial,status=status,detail=detail,y=y})end
  assert(earlyEnabled()and step().kind=="BUILD"and handoffEnabled()and serial==S.serial and m.nextJob==S.job+1 and m.cargoCap==1 and S.ready[id]~=nil and not S.acks[id],"Wrong fully loaded recovery phase")
  if not S.active then result("WAIT","Paused by host");return end
  local q=m.pos;local park=S.parks[idx];local slot=dockSlot(id);local d=dockInfo(slot)
  assert(type(q)=="table"and C.integer(q.x)and C.integer(q.y)and C.integer(q.z),"Invalid recovery GPS")
  local function inside(v)
   return v and C.integer(v.x)and C.integer(v.y)and C.integer(v.z)and v.x>=S.origin.x-23 and v.x<=S.origin.x+9 and v.z>=S.dock.z-9 and v.z<=S.dock.z+2 and v.y>=S.dock.y and v.y<=S.origin.y+64
  end
  assert(inside(q),"Recovery outside compact depot")
  if not freshGPS(id,serial,q)then result("WAIT","Waiting for fresh loaded-worker GPS");return end
  if S.earlyFlights[id]then result("DEFER","Finish saved independent return first");return end
  local own=leaseFor(slot);local ret=S.returnLeases[slot]
  for n,v in pairs(S.dockLeases or {})do if v.id==id then assert(n==slot and v.serial==serial,"Conflicting loaded recovery dock lease")end end
  for n,v in pairs(S.returnLeases)do if v.id==id then assert(n==slot and v.serial==serial,"Conflicting loaded recovery return lease")end end
  -- Never destroy staged or uncertain materials, even if the worker has
  -- a full inventory. A peer's dock or lane is completely untouched.
  if own and own.id==id then
   local batch=batchFor(slot)
   if batch and batch.status~="READY"then result("DEFER","Own dock stage still pending");return end
   local contents=M.list(d.pickup)
   for i=1,16 do if contents[i]then result("DEFER","Own staged materials still present");return end end
  end
  if samePos(q,park)then
   if own and own.id==id then S.dockLeases[slot]=nil end
   if ret and ret.id==id then S.returnLeases[slot]=nil end
   if S.depotSweep and S.depotSweep.id==id then S.depotSweep=nil end
   S.earlyParked[id]=serial;S.lastReleased[id]=serial;S.lastReturned[id]=serial
   persist();result("PARKED","Verified loaded cargo at own park");return
  end
  local sweep=S.depotSweep
  if sweep then
   assert(sweep.serial==serial,"Old depot recovery lease")
   if sweep.id~=id then result("WAIT","Another loaded Turtle returning to park");return end
   persist();result("MOVE","Resume reserved depot recovery",sweep.y);return
  end
  -- Do not reinterpret a live build or a normal refill. Only the last
  -- three uncommitted workers of the legacy wave may use this broad
  -- rescue route, once all remaining workers are physically at depot.
  local count=0
  for _,peer in ipairs(S.ids)do
   if S.earlyPrepared[peer]==S.job+1 and S.acks[peer]then count=count+1
   else
    local r=S.reports[peer]
    if S.earlyFlights[peer]or not r or r.serial~=serial or not lastSeen[peer]or os.clock()-lastSeen[peer]>=10 or not inside(r.pos)then
     result("DEFER","Other workers still returning or offline");return
    end
   end
  end
  if count<#S.ids-3 then result("DEFER","Normal refill schedule still active");return end
  S.depotSweep={id=id,serial=serial,y=q.y};persist();result("MOVE","Reserved one loaded-worker depot recovery",q.y);return
 end
 -- During that exclusive rescue, a peer may complete its existing
 -- acknowledgements, but no new conflicting movement grant is created.
 if S.depotSweep and S.depotSweep.id~=id and (m.kind=="lease"or m.kind=="exitlane"or m.kind=="handoff_resume")then
  reply(id,{kind=m.kind.."_reply",serial=serial,status="WAIT",detail="Another loaded Turtle returning to park"});return
 end
 if m.kind=="handoff_resume"then
  local function result(status,detail)reply(id,{kind="handoff_resume_reply",serial=serial,status=status,detail=detail,rearExit=status=="GRANTED"or nil})end
  local phase=step().kind;local legacy=earlyEnabled()and phase=="BUILD"
  assert(serial==S.serial and S.ready[id]~=nil and handoffEnabled()and (phase=="LOAD"or phase=="CLEANUP"or legacy)and not S.acks[id]and not S.earlyFlights[id],"Wrong handoff repair phase")
  if not S.active then result("WAIT","Paused by host");return end
  local park=S.parks[idx];local slot=dockSlot(id);local d=dockInfo(slot);local own=leaseFor(slot);local ret=S.returnLeases[slot];local q=m.pos
  assert(type(q)=="table"and C.integer(q.x)and C.integer(q.y)and C.integer(q.z),"Invalid handoff GPS")
  if not freshGPS(id,serial,q)then result("WAIT","Waiting for verified handoff GPS");return end
  if samePos(q,park)and (legacy or S.lastReleased[id]==serial)then result("PARKED","Already at assigned park");return end
  if S.lastReleased[id]==serial and ret and ret.id==id and ret.serial==serial then result("RELEASED","Dock already released");return end
  if ret and (ret.id~=id or ret.serial~=serial or ret.yield)then result("WAIT","Waiting for own outbound lane");return end
  for n,v in pairs(S.dockLeases or {})do if v.id==id then assert(n==slot and v.serial==serial,"Conflicting handoff dock lease")end end
  for n,v in pairs(S.returnLeases)do if v.id==id then assert(n==slot and v.serial==serial,"Conflicting handoff return lease")end end
  local exitY=math.max(d.pos.y,park.y)+2+2*(slot-1)
  local low=legacy and q.x>=S.origin.x-23 and q.x<=S.origin.x+9 and q.z>=S.dock.z-9 and q.z<=S.dock.z+2 and q.y>=S.dock.y and q.y<=park.y+1
  if low then
   for _,v in pairs(S.returnLeases)do if v.lowRescue and v.id~=id then result("WAIT","Another Turtle clearing depot");return end end
   if own and own.id==id then
    local batch=batchFor(slot);assert(not batch or batch.status=="READY","Own dock batch still pending")
    local contents=M.list(d.pickup);for i=1,16 do assert(not contents[i],"Own dock still contains staged materials")end
   end
   S.returnLeases[slot]={id=id,serial=serial,lowRescue=true,rearExit=true};persist();result("LOW","Recover from low depot to own park");return
  end
  local near=math.abs(q.x-d.pos.x)<=1 and math.abs(q.z-d.pos.z)<=2 and math.abs(q.y-exitY)<=1
  local column=own and own.id==id and q.x==d.pos.x and q.z>=d.pos.z and q.z<=d.pos.z+2 and q.y>=d.pos.y and q.y<=exitY
  assert(near or column,"Handoff GPS outside assigned exit; inspect actual position")
  assert(legacy or own and own.id==id,"No matching handoff dock lease")
  S.returnLeases[slot]={id=id,serial=serial,rearExit=true};persist();result("GRANTED","Recovered assigned outbound lane");return
 end
 if m.kind=="yield_done"then
  assert(serial==S.serial and S.ready[id]~=nil and handoffEnabled()and earlyEnabled()and step().kind=="BUILD","Wrong dock-yield phase")
  assert(samePos(m.pos,S.parks[idx]),"Yield must reach own GPS park")
  S.yieldReturned=S.yieldReturned or{}
  if S.yieldReturned[id]~=serial then
   local slot=dockSlot(id);local ret=S.returnLeases[slot]
   assert(ret and ret.yield and ret.id==id and ret.serial==serial,"No matching yield lane")
   if not freshParkGPS(id,idx,serial)then reply(id,{kind="yield_done_reply",serial=serial,status="WAIT",detail="Waiting for verified evacuation park GPS"});return end
   S.returnLeases[slot]=nil;S.earlyParked[id]=serial;S.yieldReturned[id]=serial
  end
  persist();reply(id,{kind="yield_done_reply",serial=serial,status="OK"});return
 end
 if m.kind=="return_done"then
  if (S.lastReturned[id]or 0)>=serial then reply(id,{kind="return_done_reply",serial=serial,status="OK"});return end
  assert(serial==S.serial and S.ready[id]~=nil and handoffEnabled(),"Wrong return phase")
  local slot=dockSlot(id);local ret=S.returnLeases[slot]
  assert(samePos(m.pos,S.parks[idx]),"Return must reach assigned GPS park")
  local normal=ret and ret.id==id and ret.serial==serial and (S.lastReleased[id]or 0)>=serial
  if normal then S.returnLeases[slot]=nil
  else
   -- Recovery of the old unsaved handoff, ONLY during the remaining legacy
   -- independent BUILD. The worker's durable HANDOFF_RETURN state plus a
   -- current GPS report at its own park proves it is no longer on the lane.
   assert(S.active and earlyEnabled()and step().kind=="BUILD"and not S.acks[id]and not S.earlyFlights[id]and (S.lastReleased[id]or 0)<=serial,"No matching outbound lane")
   if not freshParkGPS(id,idx,serial)then reply(id,{kind="return_done_reply",serial=serial,status="WAIT",detail="Waiting for current return GPS at own park"});return end
   for n,l in pairs(S.dockLeases or {})do if l.id==id then assert(n==slot and l.serial==serial,"Conflicting dock lease")end end
   for n,l in pairs(S.returnLeases)do if l.id==id then assert(n==slot and l.serial==serial,"Conflicting outbound lease")end end
   local l=leaseFor(slot)
   if l and l.id==id then
    local batch=batchFor(slot);assert(not batch or batch.status=="READY","Saved dock batch still pending")
    local contents=M.list(dockInfo(slot).pickup);for i=1,16 do assert(not contents[i],"Saved dock still contains staged materials")end
    S.dockLeases[slot]=nil
   end
   if ret and ret.id==id then S.returnLeases[slot]=nil end
   -- A newer worker's lease is untouched. No cargo is restaged; the worker
   -- still performs the existing exact manifest check before early_ready.
   S.earlyParked[id]=serial;S.lastReleased[id]=serial
  end
  S.lastReturned[id]=serial;persist()
  reply(id,{kind="return_done_reply",serial=serial,status="OK"});return
 end
 local released=S.lastReleased[id]or 0
 if m.kind=="release"and serial<=released then reply(id,{kind="release_reply",serial=serial,status="OK"});return end
 assert(serial==S.serial and S.ready[id]~=nil and not S.acks[id],"Wrong dock phase")
 local p=step()
 if S.active and earlyEnabled()and p.kind=="BUILD"and m.kind=="lease"and handoffEnabled()and m.yieldCap==1 and not S.earlyFlights[id]then
  local slot=dockSlot(id);local d=dockInfo(slot);local l=leaseFor(slot);local ret=S.returnLeases[slot]
  local report=S.reports[id];local q=report and report.pos
  local low=m.depotRescueCap==1 and q and C.integer(q.x)and C.integer(q.y)and C.integer(q.z)
   and q.x>=S.origin.x-23 and q.x<=S.origin.x+9 and q.z>=S.dock.z-9 and q.z<=S.dock.z+2
   and q.y>=S.dock.y and q.y<=S.parks[idx].y+1 and freshGPS(id,serial,q)
   and not samePos(q,S.parks[idx]) and S.earlyParked[id]~=serial
  if not(l and l.id==id)and ((ret and ret.yield and ret.id==id and ret.serial==serial)or freshGPS(id,serial,d.pos)or low)then
   -- A stranded old worker physically occupies its dock without an owned
   -- manifest. Evacuate without accessing the chest. The current inbound
   -- holder waits outside while the orphan uses the lower outbound lane.
   if ret and not(ret.yield and ret.id==id and ret.serial==serial)then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Waiting for clear evacuation lane"});return end
   for n,v in pairs(S.dockLeases or{})do assert(v.id~=id,"Conflicting evacuation dock lease")end
   for n,v in pairs(S.returnLeases)do if v.id==id then assert(n==slot and v.serial==serial and v.yield,"Conflicting evacuation lane")end end
   S.yieldReturned=S.yieldReturned or{};S.yieldReturned[id]=nil
   -- Only one broad low-depot rescue may be granted at a time.
   local old=ret and ret.yield and ret.id==id and ret
   low=old and old.lowRescue or (not old and low and not samePos(q,d.pos)) or false
   if low then for _,r in pairs(S.returnLeases)do
    if r.lowRescue and r.id~=id then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Another Turtle clearing depot"});return end
   end end
   S.returnLeases[slot]={id=id,serial=serial,yield=true,lowRescue=low or nil};persist()
   reply(id,{kind="lease_reply",serial=serial,status="YIELD",lowRescue=low or nil,rearExit=true,detail="Clear orphaned dock without touching chest",dock={slot=slot,x=d.pos.x,y=d.pos.y,z=d.pos.z,layout=16,handoff=true}});return
  end
 end
 if S.active and earlyEnabled()and p.kind=="BUILD"and m.kind=="release"and m.early and handoffEnabled()and not S.earlyFlights[id]then
  local slot=dockSlot(id);local d=dockInfo(slot);local l=leaseFor(slot);local ret=S.returnLeases[slot]
  if not(l and l.id==id and ret and ret.id==id and ret.serial==serial and S.earlyParked[id]==serial)then
   local exitY=math.max(d.pos.y,S.parks[idx].y)+2+2*(slot-1);local exit={x=d.pos.x,y=exitY,z=d.pos.z-1};if m.rearExitCap==1 and samePos(m.pos,{x=d.pos.x,y=exitY,z=d.pos.z+1})then exit.z=d.pos.z+1 end
   assert(samePos(m.pos,exit),"Handoff recovery requires exact dock exit")
   if not freshGPS(id,serial,exit)or ret and ret.id~=id then reply(id,{kind="release_reply",serial=serial,status="WAIT",detail="Waiting for verified exit and clear outbound lane"});return end
   for n,v in pairs(S.returnLeases)do if v.id==id then assert(n==slot and v.serial==serial,"Conflicting outbound lease")end end
   for n,v in pairs(S.dockLeases or {})do if v.id==id then assert(n==slot and v.serial==serial,"Conflicting dock lease")end end
   S.earlyParked[id]=serial
   if not ret then S.returnLeases[slot]={id=id,serial=serial,rearExit=m.rearExitCap==1 or nil}end
   if m.rearExitCap==1 then S.returnLeases[slot].rearExit=true end
   if not(l and l.id==id)then
    -- Dock was already released or its old record was lost. Never touch
    -- someone else's chest contents. Reserve just this outbound lane.
    S.lastReleased[id]=serial;persist();reply(id,{kind="release_reply",serial=serial,status="OK"});return
   end
   persist() -- normal release below still validates the worker's own batch
  end
 end
 local earlyLoad=earlyEnabled()and p.kind=="BUILD"and S.earlyParked[id]==serial and not S.earlyFlights[id]
 if not earlyLoad and earlyEnabled()and p.kind=="BUILD"then
  earlyLoad=restoreEarlyPark(id,idx,serial,m.kind=="lease")
  if not earlyLoad and m.kind=="lease"then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Waiting for verified park GPS or saved dock lease"});return end
 end
 assert(p.kind=="LOAD"or p.kind=="CLEANUP"or earlyLoad,"Dock closed during group flight/build")
 local slot=dockSlot(id);local d=dockInfo(slot);local lease=leaseFor(slot)
 if m.kind=="lease"then
  local ret=S.returnLeases[slot]
  if ret and ret.yield and ret.id~=id then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Dock evacuation in progress"});return end
  if handoffEnabled()and m.handoffCap~=1 then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Update worker for split dock lanes"});return end
  if S.docks and (not (m.dockCap==3 or #S.docks<=8 and m.dockCap==2 or #S.docks==4 and m.dockCap==1))then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Update worker for "..#S.docks.." docks"});return end
  if not lease then
   if S.docks then
    -- A row has its own dock and isolated route. Other rows never wait
    -- for this dock; one durable lease per chest prevents mixing.
    if not pcall(M.list,d.pickup)then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Dock "..slot.." unavailable"});return end
    S.dockLeases[slot]={id=id,serial=serial};persist()
   else
    if not queued[id]then queue[#queue+1]=id end;queued[id]=os.clock()
    while queue[1]and os.clock()-(queued[queue[1]]or 0)>20 do removeQueue(queue[1])end
    if queue[1]==id then
     if not pcall(M.list,S.pickup)then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Shared chest unavailable"});return end
     removeQueue(id);S.lease={id=id,serial=serial};S.supply=nil;persist()
    end
   end
  elseif not S.docks and lease.id~=id then if not queued[id]then queue[#queue+1]=id end;queued[id]=os.clock()end
  lease=leaseFor(slot)
  reply(id,{kind="lease_reply",serial=serial,status=lease and lease.id==id and lease.serial==serial and"GRANTED"or"WAIT",dock=S.docks and {slot=slot,x=d.pos.x,y=d.pos.y,z=d.pos.z,layout=#S.docks>=8 and #S.docks or nil,handoff=handoffEnabled()and m.handoffCap==1 or nil}or nil,pipeline=S.docks and #S.docks>=8 and (m.dockCap==2 or m.dockCap==3) or nil,detail=S.docks and("Dock "..slot)or nil});return
 end
 assert(lease and lease.id==id and lease.serial==serial,"No matching dock lease")
 local batch=batchFor(slot);local cfg=dockConfig(slot)
 if m.kind=="exitlane"then
  assert(handoffEnabled(),"No separate outbound lane")
  local ret=S.returnLeases[slot]
  if not ret then S.returnLeases[slot]={id=id,serial=serial};persist();ret=S.returnLeases[slot]end
  local granted=ret.id==id and ret.serial==serial and not ret.yield
  if granted and m.rearExitCap==1 and not ret.rearExit then ret.rearExit=true;persist()end
  reply(id,{kind="exitlane_reply",serial=serial,status=granted and"GRANTED"or"WAIT",rearExit=granted and ret.rearExit or nil,detail="Waiting for clear outbound dock lane"});return
 end
 if m.kind=="release"then
  if m.early then
   assert(handoffEnabled(),"Early handoff not enabled")
   local ret=S.returnLeases[slot]
   assert(ret and ret.id==id and ret.serial==serial,"No matching outbound lane")
   local exitY=math.max(d.pos.y,S.parks[idx].y)+2+2*(slot-1)
   local rear=ret.rearExit and m.rearExitCap==1 and samePos(m.pos,{x=d.pos.x,y=exitY,z=d.pos.z+1})
   assert(samePos(m.pos,{x=d.pos.x,y=exitY,z=d.pos.z-1})or rear,"Worker has not cleared the dock column")
   if rear and not freshGPS(id,serial,m.pos)then reply(id,{kind="release_reply",serial=serial,status="WAIT",detail="Verifying rear exit GPS"});return end
  elseif handoffEnabled()then error("Split dock must use verified early handoff",0)end
  assert(not batch or batch.status=="READY","Pending batch")
  if not batch then M.clearStage(cfg)else local contents=M.list(d.pickup);for i=1,16 do assert(not contents[i],"Staged materials still in dock")end end
  S.lastReleased[id]=serial
  if S.docks then S.dockLeases[slot]=nil else S.supply=nil;S.lease=nil end
  persist();reply(id,{kind="release_reply",serial=serial,status="OK"});return
 elseif m.kind=="recover"then
  local p=S.reports[id]
  assert(p and(p.status=="PAUSED"or p.status=="BLOCKED")and samePos(p.pos,d.pos),"Pause lease owner directly above dock")
  local _,amount=M.makeManifest(m.need,palette)
  assert(batch and M.same(batch.need,amount),"No matching manifest to recover")
  batch.status="PREP";batch.error=nil;persist();reply(id,{kind="recover_reply",serial=serial,status="OK"});return
 elseif m.kind=="supply"or m.kind=="preload"then
  local pre=m.kind=="preload"
  if pre then assert(S.docks and #S.docks>=8 and (m.dockCap==2 or m.dockCap==3) and (p.kind=="LOAD"or earlyLoad),"No pipeline lease")end
  local slots,amount=M.makeManifest(m.need,palette)
  if not batch then batch={need=amount,status="PREP"};setBatch(slot,batch);persist()
  else assert(M.same(amount,batch.need),"Supply manifest changed")end
  -- Old prefetched batches could record the serialization error after clearing
  -- the stage but before any fill. Only that exact, now-fixed save error may
  -- resume FILL; the inventory methods still verify every actual transfer.
  if batch.error=="Cannot serialize table with recursive entries"and batch.status=="FILL"then batch.error=nil;persist()end
  if batch.error then error(batch.error,0)end
  if batch.status=="READY"then if not pre then reply(id,{kind="supply_reply",serial=serial,status="READY",counts=M.validateDock(M.list(d.pickup),slots,true)})end;return end
  local ok,missing,counts=pcall(function()
   if batch.status=="PREP"then M.clearStage(cfg);batch.status="FILL";persist()end
   return M.fill(cfg,slots)
  end)
  if not ok then
   -- Prefetch is asynchronous: retain a hard transfer error for the normal
   -- supply request instead of silently retrying an uncertain operation.
   if pre and not tostring(missing):find("Cannot list "..d.pickup,1,true)then batch.error=tostring(missing);persist()end
   error(missing,0)
  end
  if next(missing)then
   local names={};for k,q in pairs(missing)do names[#names+1]=q.." x "..palette[k].label end
   if not pre then reply(id,{kind="supply_reply",serial=serial,status="WAIT",detail=table.concat(names,", "),counts=counts})end
  else assert(M.same(counts,amount),"Supply mismatch");batch.status="READY";persist();if not pre then reply(id,{kind="supply_reply",serial=serial,status="READY",counts=counts})end end
 end
end
local function handle(id,m)
 if not indexOf(id)or type(m)~="table"then return end
 local ok,err=pcall(onMessage,id,m)
 if not ok then
  local kind=({legacy_loaded="legacy_loaded_reply",handoff_resume="handoff_resume_reply",yield_done="yield_done_reply",stage_request="stage_request_reply",stage_done="stage_done_reply",early_route="early_route_reply",early_park="early_park_reply",early_ready="early_ready_reply",skipload="skipload_reply",exitlane="exitlane_reply",return_done="return_done_reply",pace="pace_reply",parkcheck="parkcheck_reply",config="config_reply",setup_arrived="setup_arrived_reply",ready="ready_reply",ack="ack_reply",lease="lease_reply",supply="supply_reply",release="release_reply",recover="recover_reply"})[m.kind]
  if kind then local msg=tostring(err):gsub("^.-%.lua:%d+:%s*","");local retry=msg:find("Cannot list "..dockInfo(dockSlot(id)).pickup,1,true)~=nil
   reply(id,{kind=kind,serial=m.serial,status=retry and"WAIT"or"ERROR",detail=retry and"Shared chest offline; waiting"or msg})end
 end
end
local function command(action)
 local accepted=true
 if action=="start"then
  if not S.complete and allReady()and not S.setupLease then S.active=true;S.waitingRegion=nil;S.autoAlignPending=nil
  else accepted=false end
 elseif action=="pause"then S.active=false;S.autoAlignPending=nil
 elseif action=="depot"then
  if S.complete then S.depotRequested=nil;S.active=false
  elseif not allReady()or S.setupLease then accepted=false
  else
   S.depotRequested=true
   local bi=buildIndex()
   -- Existing independent-return waves cannot be reinterpreted while some
   -- workers already carry next-wave cargo; finish that one legacy wave.
   if bi and S.step>1 and S.step<=bi and not earlyEnabled()then
    S.recallJob=S.job;S.active=true;S.waitingRegion=nil;S.autoAlignPending=nil
   elseif not S.waitingRegion then S.active=true end
  end
 end
 if action=="start"or action=="pause"or action=="depot"then if accepted then bumpControl()end;persist()end
 if accepted then
  local signal=action=="depot"and(S.active and"start"or"pause")or action
  for _,id in ipairs(S.ids)do reply(id,{kind="command",action=signal})end
 else print("Awaiting all ready workers or construction complete")end
 return accepted
end
local autoOnlineSince=nil
local function autoTick()
 if not S.autoAlign or not S.autoAlignPending or not S.waitingRegion or S.active then autoOnlineSince=nil;return end
 for _,id in ipairs(S.ids)do
  if not lastSeen[id]or os.clock()-lastSeen[id]>8 then autoOnlineSince=nil;return end
 end
 autoOnlineSince=autoOnlineSince or os.clock()
 if os.clock()-autoOnlineSince>=2 then
  command("start");autoOnlineSince=nil
 end
end
-- Equal-weight fleet readiness plus each worker's verified material fraction.
-- Actual readiness is always authoritative. 100% cannot appear before
-- all load barriers have been committed, even if all cargo is aboard.
local function loadSnapshot()
 if S.complete then return nil end
 local phase=step().kind;local target=S.job;local mode="LOAD"
 if phase=="BUILD"and earlyEnabled()then target=target+1;mode="NEXT"
 elseif phase=="CLEANUP"then mode="CLEANUP"
 elseif S.step==2 and (phase=="XLANE"or phase=="UP")then
  return{pct=100,ready=#S.ids,fleet=#S.ids,mode="DEPART",target=target,check=S.parkAudit~=nil}
 elseif phase~="LOAD"then return nil end
 local total,ready,weight,material,required,known=#S.ids,0,0,0,0,0
 for _,id in ipairs(S.ids)do
  local committed=mode=="NEXT"and S.earlyPrepared[id]==target or mode~="NEXT"and S.acks[id]
  local p=S.reports[id]or {};local m=p.loadMeter
  local valid=type(m)=="table"and m.job==target and m.serial==S.serial and type(m.total)=="number"and type(m.have)=="number"and C.integer(m.total)and C.integer(m.have)and m.total>=0 and m.total<=135248 and m.have>=0 and m.have<=m.total
  if valid then known=known+1;required=required+m.total;material=material+(committed and m.total or m.have)end
  if committed then ready=ready+1;weight=weight+1
  elseif valid and m.total>0 then weight=weight+math.min(.99,m.have/m.total)
  elseif mode=="LOAD"and S.earlyPrepared[id]==target and not valid then weight=weight+.99 end
 end
 local pct=total>0 and math.floor(100*weight/total)or 0
 pct=ready==total and total>0 and 100 or math.min(99,pct)
 return{pct=pct,ready=ready,fleet=total,mode=mode,target=target,material=known==total and material or nil,required=known==total and required or nil}
end
local function remoteState()
 local total=baseline();local workers={};local loading=loadSnapshot()
 for i,id in ipairs(S.ids)do
  local p=S.reports[id]or{};local online=lastSeen[id]and os.clock()-lastSeen[id]<10
  local done=math.max(S.progress[id]or 0,p.done or 0);total=total+done
  workers[i]={id=id,done=done,status=not online and"OFFLINE"or(S.acks[id]and(S.departStages and S.departStages.done[id]=="TOP"and"STAGED"or"SYNC WAIT")or(p.status or"READY")),detail=p.detail,fuel=p.fuel,loadMeter=loading and type(p.loadMeter)=="table"and p.loadMeter.job==loading.target and p.loadMeter or nil}
  if p.pos then workers[i].pos={x=p.pos.x,y=p.pos.y,z=p.pos.z}end
 end
 local cx,cz,cx2,cz2,nchunks
 if S.job<=#G.jobs then cx,cz,cx2,cz2,nchunks=G.bounds(S.origin,S.job,S.balanceFrom)end
 return{kind="remote_reply",status="OK",lastNonce=S.remote.lastNonce,active=S.active,complete=S.complete,waitingRegion=S.waitingRegion or false,autoAlignPending=S.autoAlignPending or false,depotRequested=S.depotRequested or false,phase=S.complete and"COMPLETE"or step().kind,job=math.min(S.job,#G.jobs)-(S.fullFrom and S.job>G.legacyJobs and G.legacyJobs-S.fullFrom+1 or 0),jobs=#G.jobs-(S.fullFrom and G.legacyJobs-S.fullFrom+1 or 0),fleetSize=#S.ids,total=total,target=135248,cx=cx,cz=cz,cx2=cx2,cz2=cz2,nchunks=nchunks,workers=workers,dockID=activeDockID(),loading=loading}
end
local function remoteHandle(id,m)
 if not S.remote or id~=S.remote.id or type(m)~="table"or m.key~=S.remote.key then return end
 local result
 if m.action=="start"or m.action=="pause"or m.action=="depot"then
  local nonce=C.integer(m.nonce)
  if not nonce or nonce<1 or nonce<S.remote.lastNonce then result="STALE COMMAND"
  elseif nonce==S.remote.lastNonce then
   if m.action~=S.remote.lastAction then result="STALE COMMAND"else result=S.remote.lastResult or"ALREADY ACKNOWLEDGED"end
  else
   S.remote.lastNonce=nonce;S.remote.lastAction=m.action
   -- Commit nonce and requested state together before broadcasting start/pause.
   S.remote.lastResult=m.action=="start"and(S.complete or not allReady())and"WAIT FOR ALL WORKERS"or"APPLIED"
   if (m.action=="start"or m.action=="depot")and S.job<=#G.jobs and S.job>=S.balanceFrom and G.extra[S.job]and m.chunkCap~=1 then
    S.remote.lastResult="UPDATE POCKET FOR 12 CHUNKS";persist();result=S.remote.lastResult
   else
    local ok=command(m.action)
    if m.action=="depot"then S.remote.lastResult=ok and (S.complete and"AT DEPOT"or(S.recallJob==S.job and"RECALLING"or"RETURN QUEUED"))or"WAIT FOR ALL WORKERS";persist()end
    result=ok and S.remote.lastResult or "WAIT FOR ALL WORKERS"
   end
  end
 elseif m.action~="status"then return end
 local r=remoteState();r.request=m.request;r.result=result
 rednet.send(id,r,REMOTE)
end
local selected,page,mon=nil,1,peripheral.find("monitor");if mon then pcall(mon.setTextScale,1)end
local function draw(t)
 local w,h=t.getSize()
 local function row(y,s,fg,bg)
  if y<1 or y>h then return end
  t.setCursorPos(1,y);if t.isColor()then t.setTextColor(fg or colors.white);t.setBackgroundColor(bg or colors.black)end
  t.write((s..string.rep(" ",w)):sub(1,w))
 end
 local total=baseline();for _,id in ipairs(S.ids)do total=total+math.max(S.progress[id]or 0,S.reports[id]and S.reports[id].done or 0)end
 row(1,(" ECLIPSE LUNA | %d WORKERS | PAGE %d/%d"):format(#S.ids,page,math.ceil(#S.ids/8)),colors.white,colors.blue)
 row(2,("%d / 135248 blocks (%.2f%%)"):format(total,100*total/135248),colors.lime)
 local phase=S.complete and"COMPLETE"or step().kind
 local loading=loadSnapshot()
 if loading then
  local prefix=loading.mode=="NEXT"and"NEXT LOAD"or loading.mode=="DEPART"and"LOAD"or phase
  phase=("%s %d%% %d/%d %s"):format(prefix,loading.pct,loading.ready,loading.fleet,loading.check and"CHECK"or"READY")
 end
 local cx,cz,cx2,cz2,nchunks
 if S.job<=#G.jobs then cx,cz,cx2,cz2,nchunks=G.bounds(S.origin,S.job,S.balanceFrom)end
 row(3,(" Wave %d/%d | %s %s"):format(math.min(S.job,#G.jobs)-(S.fullFrom and S.job>G.legacyJobs and G.legacyJobs-S.fullFrom+1 or 0),#G.jobs-(S.fullFrom and G.legacyJobs-S.fullFrom+1 or 0),phase,S.waitingRegion and(S.autoAlignPending and("AUTO ALIGN "..tostring(nchunks or 9).." CHUNKS")or("LOAD "..tostring(nchunks or 9).." CHUNKS / S"))or(S.depotRequested and(S.recallJob==S.job and"RECALL"or"RETURN QUEUED")or(S.active and""or"PAUSED"))),colors.yellow)
 if cx then row(4,(" Load %d chunks X%d-%d Z%d-%d"):format(nchunks,cx,cx2,cz,cz2),colors.cyan)else row(4," Final dock cleanup",colors.cyan)end
 for y=5,h-2 do row(y,"")end
 for n=1,8 do local i=(page-1)*8+n;local id=S.ids[i];if id then local p=S.reports[id]or{};local online=lastSeen[id]and os.clock()-lastSeen[id]<10
  local status=not online and"OFFLINE"or(S.acks[id]and(S.departStages and S.departStages.done[id]=="TOP"and"STAGED"or"SYNC WAIT")or(p.status or"READY"))
  row(n+4,("%d [%d] %-13s %d"):format(n,id,status,p.done or 0),online and(status=="BLOCKED"and colors.red or colors.cyan)or colors.orange)
 end end
 local id=selected or activeDockID();local p=id and S.reports[id]
 if p then local y=13;row(y," GPS "..id..": "..C.pos(p.pos),colors.lightGray);y=y+1;local txt=tostring(p.detail or p.status);if loading and type(p.loadMeter)=="table"and p.loadMeter.job==loading.target then txt=("Cargo %d/%d | "):format(p.loadMeter.have or 0,p.loadMeter.total or 0)..txt end;while#txt>0 and y<=h-2 do row(y,txt:sub(1,w),colors.orange);txt=txt:sub(w+1);y=y+1 end end
 if S.docks and h>=17 then
  local a={};for i=1,#S.docks do local l=leaseFor(i);a[i]=i..":"..(l and l.id or "-")end
  if #a==16 then local start=((page-1)%4)*4+1;row(h-2," Docks "..table.concat(a," ",start,start+3),colors.lime)
  elseif #a==8 then row(h-3," Docks "..table.concat(a," ",1,4),colors.lime);row(h-2," Docks "..table.concat(a," ",5,8),colors.lime)
  else row(h-2," Docks "..table.concat(a," "),colors.lime)end
 end
 row(h-1," [S] START / RESUME  [P] PAUSE  [R] STATUS",colors.white,colors.blue)
 row(h," [1-8] DETAILS  [9] PAGE   [D] RETURN",colors.lightGray)
end
local function refresh()draw(term);if mon then pcall(draw,mon)end end
local function controls()
 while true do local e,a,x,y=os.pullEvent()
  if e=="char"then a=a:lower();if a=="s"then command("start")elseif a=="p"then command("pause")elseif a=="d"then command("depot")elseif a=="r"then command("status")elseif a=="0"then selected=nil elseif a=="9"then page=page%math.ceil(#S.ids/8)+1;selected=nil elseif tonumber(a)and tonumber(a)>=1 and tonumber(a)<=8 then selected=S.ids[(page-1)*8+tonumber(a)]end;refresh()
  elseif e=="mouse_click"then local _,h=term.getSize()
   if y==h and x>=26 then command("depot")elseif y==h and x>=16 then page=page%math.ceil(#S.ids/8)+1;selected=nil elseif y==h-1 then if x<=19 then command("start")elseif x<=30 then command("pause")else command("status")end elseif y>=5 and y<=12 then selected=S.ids[(page-1)*8+y-4]end;refresh()
  elseif e=="monitor_touch"and mon then local _,h=mon.getSize();if y==h-1 then if x<=19 then command("start")elseif x<=30 then command("pause")else command("status")end elseif y==h and x>=26 then command("depot")elseif y==h and x>=16 then page=page%math.ceil(#S.ids/8)+1;selected=nil elseif y>=5 and y<=12 then selected=S.ids[(page-1)*8+y-4]end;refresh()end
 end
end
local function receive()
 while true do local id,m,proto=rednet.receive()
  if proto==C.proto then handle(id,m)
  elseif proto==REMOTE then pcall(remoteHandle,id,m)end
 end
end
local function timer()while true do autoTick();refresh();sleep(1)end end
if rawget(_G,"LUNA_GROUP_TEST")then return{onMessage=handle,state=function()return S end,command=command,remoteHandle=remoteHandle,autoTick=autoTick,loadSnapshot=loadSnapshot}end
parallel.waitForAny(receive,controls,timer)
