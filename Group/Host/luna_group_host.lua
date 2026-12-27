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
 local f=assert(fs.open(path,"r"),"Cannot read "..path);local s=f.readAll();f.close();return s
end
function U.write(path,data)
 local f=assert(fs.open(path,"w"),"Cannot write "..path);f.write(data);f.close()
 assert(U.read(path)==data,"Write verification failed for "..path)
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
 U.write(tmp,data);assert(U.hash(U.read(tmp))==hash,"Staged checksum mismatch")
 -- The known default startup can restore a verified staged worker or backup
 -- if power is interrupted between the two rename operations.
 local boot="startup.lua"
 if fs.exists(boot)then
  local original=U.read(boot)
  local basic='sleep(5)\nwhile true do\n shell.run("'..name:gsub("%.lua$","")..'","auto")\n sleep(10)\nend\n'
  if original==basic then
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
 return {x=r.x+18+2*((i-1)%2),z=r.z+18+2*math.floor((i-1)/2)}
end
function G.strip(origin,job,i)
 local r=G.region(origin,job);return r.x+(i-1)*6,r.x+i*6-1,r.z,r.z+47
end
function G.steps(origin,parks,job)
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
 return x1,z1,x2,z2,(x2-x1+1)*(z2-z1+1)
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
 print("luna_group_host parkheight Y | updateworkers")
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
if cmd=="parkheight"then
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
 local deadline=os.clock()+120;local last=-100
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
local function indexOf(id)for i,n in ipairs(S.ids)do if id==n then return i end end end
local function positions()for i,id in ipairs(S.ids)do print(id.." => "..C.pos(S.parks[i]))end;print("Dock: "..C.pos(S.dock))end
if cmd=="positions"then positions();return end
if cmd=="status"then
 local report={};for k,v in pairs(S)do report[k]=v end
 if S.remote then report.remote={id=S.remote.id,lastNonce=S.remote.lastNonce}end
 print(textutils.serialize(report));return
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
local function bumpControl()S.controlRev=S.controlRev+1 end
local function reply(id,m)
 m.controlRev=S.controlRev;m.running=S.active and not S.complete or false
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
 local v={};for i,id in ipairs(S.ids)do v[i]=S.ready[id]end;return v
end
local stepsCache,stepsJob
local function step()
 if S.relocating then return {kind="RELOCATE",parkY=S.relocating.y}end
 if S.job>#G.jobs then return {kind="CLEANUP"}end
 if stepsJob~=S.job then stepsCache=G.steps(S.origin,S.parks,S.job);stepsJob=S.job end
 return stepsCache[S.step]
end
local function advance()
 for _,id in ipairs(S.ids)do if not S.acks[id]then return end end
 assert(not S.lease,"Cannot advance while a dock lease is held")
 local wasActive=S.active
 local finished=step().kind
 if S.relocating then
  for _,p in ipairs(S.parks)do p.y=S.relocating.y end
  S.relocating=nil;S.parkHeightRequest=nil;S.serial=S.serial+1
 else
  if S.job>#G.jobs then S.complete=true;S.active=false
  else
   if S.step>=#stepsCache then S.job=S.job+1;S.step=1 else S.step=S.step+1 end
   S.serial=S.serial+1
  end
  if not S.complete and S.parkHeightRequest and (finished=="LOAD"or finished=="PARK")then
   S.relocating={y=S.parkHeightRequest}
  end
 end
 S.acks={}
 -- The durable depot request never abandons a load lease or partial
 -- construction cursor. Stop at the next all-worker park barrier.
 if S.depotRequested and (finished=="LOAD"or finished=="PARK"or finished=="RELOCATE"or finished=="CLEANUP")then
  S.depotRequested=nil;S.active=false
 end
 if not S.complete and not S.relocating and S.job<=#G.jobs and (G.jobs[S.job].wave==1 or (S.job>=S.balanceFrom and G.extra[S.job])) and step().kind=="ALIGN"then
  S.active=false;S.waitingRegion=true
 end
 if wasActive~=S.active then bumpControl()end
 persist()
end
local lastSeen,queue,queued,legacyResend={},{},{},{}
local function removeQueue(id)
 queued[id]=nil
 for i=#queue,1,-1 do if queue[i]==id then table.remove(queue,i)end end
end
local function samePos(a,b)return a and b and a.x==b.x and a.y==b.y and a.z==b.z end
local maxima={17160,16976,16926,16297,17479,16502,16844,16538}
local function onMessage(id,m)
 local idx=indexOf(id);if not idx or type(m)~="table"then return end
 if m.kind=="config"then
  reply(id,{kind="config_reply",index=idx,origin=S.origin,dock=S.dock,park=S.parks[idx],prefix=S.prefix});return
 elseif m.kind=="ready"then
  local n=C.integer(m.oldDone);local expected=S.parks[idx]
  local parkOK=samePos(m.park,expected)or(S.relocating and m.park and m.park.x==expected.x and m.park.z==expected.z and m.park.y==S.relocating.y)
  assert(n and n>=0 and n<=maxima[idx]and parkOK,"Invalid migration checkpoint")
  if S.ready[id]==nil then assert(not S.active,"Migration is already running");S.ready[id]=n;persist()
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
  reply(id,{kind="poll_reply",status="GO",serial=S.serial,job=S.job,phase=p.kind,dx=p.dx,dz=p.dz,parkY=p.parkY,oldDone=oldVector(),balanceFrom=S.balanceFrom});return
 end
 local serial=C.integer(m.serial);assert(serial and serial>=1,"Invalid phase serial")
 if m.kind=="ack"then
  if serial<S.serial or S.complete then reply(id,{kind="ack_reply",serial=serial,status="OK"});return end
  assert(serial==S.serial and S.ready[id]~=nil,"Invalid barrier acknowledgement")
  local p=step();if p.kind=="LOAD"or p.kind=="CLEANUP"then assert((S.lastReleased[id]or 0)==serial,"Dock trip not released")end
  if not S.acks[id]then
   local count=C.integer(m.done);assert(count and count>=(S.progress[id]or 0)and count<=135248,"Invalid progress")
   S.progress[id]=count;S.acks[id]=true;persist()
  end
  advance()
  reply(id,{kind="ack_reply",serial=serial,status="OK"});return
 end
 local released=S.lastReleased[id]or 0
 if m.kind=="release"and serial<=released then reply(id,{kind="release_reply",serial=serial,status="OK"});return end
 assert(serial==S.serial and S.ready[id]~=nil and not S.acks[id],"Wrong dock phase")
 local p=step();assert(p.kind=="LOAD"or p.kind=="CLEANUP","Dock closed during group flight/build")
 if m.kind=="lease"then
  if not S.lease then
   if not queued[id]then queue[#queue+1]=id end;queued[id]=os.clock()
   while queue[1]and os.clock()-(queued[queue[1]]or 0)>20 do removeQueue(queue[1])end
   if queue[1]==id then
    if not pcall(M.list,S.pickup)then reply(id,{kind="lease_reply",serial=serial,status="WAIT",detail="Shared chest unavailable"});return end
    removeQueue(id);S.lease={id=id,serial=serial};S.supply=nil;persist()
   end
  elseif S.lease.id~=id then if not queued[id]then queue[#queue+1]=id end;queued[id]=os.clock()end
  reply(id,{kind="lease_reply",serial=serial,status=S.lease and S.lease.id==id and S.lease.serial==serial and"GRANTED"or"WAIT"});return
 end
 assert(S.lease and S.lease.id==id and S.lease.serial==serial,"No matching dock lease")
 if m.kind=="release"then
  assert(not S.supply or S.supply.status=="READY","Pending batch")
  if not S.supply then M.clearStage(S)else local contents=M.list(S.pickup);for i=1,16 do assert(not contents[i],"Staged materials still in dock")end end
  S.lastReleased[id]=serial;S.supply=nil;S.lease=nil;persist()
  reply(id,{kind="release_reply",serial=serial,status="OK"});return
 elseif m.kind=="recover"then
  local p=S.reports[id]
  assert(p and(p.status=="PAUSED"or p.status=="BLOCKED")and samePos(p.pos,S.dock),"Pause lease owner directly above dock")
  local _,amount=M.makeManifest(m.need,palette)
  assert(S.supply and M.same(S.supply.need,amount),"No matching manifest to recover")
  S.supply.status="PREP";persist();reply(id,{kind="recover_reply",serial=serial,status="OK"});return
 elseif m.kind=="supply"then
  local slots,amount=M.makeManifest(m.need,palette)
  if not S.supply then S.supply={need=amount,status="PREP"};persist()
  else assert(M.same(amount,S.supply.need),"Supply manifest changed")end
  if S.supply.status=="READY"then reply(id,{kind="supply_reply",serial=serial,status="READY",counts=M.validateDock(M.list(S.pickup),slots,true)});return end
  if S.supply.status=="PREP"then M.clearStage(S);S.supply.status="FILL";persist()end
  local missing,counts=M.fill(S,slots)
  if next(missing)then
   local names={};for k,q in pairs(missing)do names[#names+1]=q.." x "..palette[k].label end
   reply(id,{kind="supply_reply",serial=serial,status="WAIT",detail=table.concat(names,", "),counts=counts})
  else assert(M.same(counts,amount),"Supply mismatch");S.supply.status="READY";persist();reply(id,{kind="supply_reply",serial=serial,status="READY",counts=counts})end
 end
end
local function handle(id,m)
 if not indexOf(id)or type(m)~="table"then return end
 local ok,err=pcall(onMessage,id,m)
 if not ok then
  local kind=({ready="ready_reply",ack="ack_reply",lease="lease_reply",supply="supply_reply",release="release_reply",recover="recover_reply"})[m.kind]
  if kind then local msg=tostring(err);local retry=msg:find("Cannot list "..S.pickup,1,true)~=nil
   reply(id,{kind=kind,serial=m.serial,status=retry and"WAIT"or"ERROR",detail=retry and"Shared chest offline; waiting"or msg})end
 end
end
local function command(action)
 local accepted=true
 if action=="start"then
  if not S.complete and allReady()then S.active=true;S.waitingRegion=nil
  else accepted=false end
 elseif action=="pause"then S.active=false
 elseif action=="depot"then
  if S.complete then S.depotRequested=nil;S.active=false
  elseif not allReady()then accepted=false
  else
   S.depotRequested=true
   -- Do not skip the operator's 9/12-chunk loading gate.
   if not S.waitingRegion then S.active=true end
  end
 end
 if action=="start"or action=="pause"or action=="depot"then if accepted then bumpControl()end;persist()end
 if accepted then
  local signal=action=="depot"and(S.active and"start"or"pause")or action
  for _,id in ipairs(S.ids)do reply(id,{kind="command",action=signal})end
 else print("Awaiting all eight ready workers or construction complete")end
 return accepted
end
local function remoteState()
 local total=baseline();local workers={}
 for i,id in ipairs(S.ids)do
  local p=S.reports[id]or{};local online=lastSeen[id]and os.clock()-lastSeen[id]<10
  local done=math.max(S.progress[id]or 0,p.done or 0);total=total+done
  workers[i]={id=id,done=done,status=not online and"OFFLINE"or(S.acks[id]and"SYNC WAIT"or(p.status or"READY")),detail=p.detail,fuel=p.fuel}
  if p.pos then workers[i].pos={x=p.pos.x,y=p.pos.y,z=p.pos.z}end
 end
 local cx,cz,cx2,cz2,nchunks
 if S.job<=#G.jobs then cx,cz,cx2,cz2,nchunks=G.bounds(S.origin,S.job,S.balanceFrom)end
 return{kind="remote_reply",status="OK",lastNonce=S.remote.lastNonce,active=S.active,complete=S.complete,waitingRegion=S.waitingRegion or false,depotRequested=S.depotRequested or false,phase=S.complete and"COMPLETE"or step().kind,job=math.min(S.job,#G.jobs),jobs=#G.jobs,total=total,target=135248,cx=cx,cz=cz,cx2=cx2,cz2=cz2,nchunks=nchunks,workers=workers,dockID=S.lease and S.lease.id}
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
    if m.action=="depot"then S.remote.lastResult=ok and (S.complete and"AT DEPOT"or"RETURN QUEUED")or"WAIT FOR ALL WORKERS";persist()end
    result=ok and S.remote.lastResult or "WAIT FOR ALL WORKERS"
   end
  end
 elseif m.action~="status"then return end
 local r=remoteState();r.request=m.request;r.result=result
 rednet.send(id,r,REMOTE)
end
local selected,mon=nil,peripheral.find("monitor");if mon then pcall(mon.setTextScale,1)end
local function draw(t)
 local w,h=t.getSize()
 local function row(y,s,fg,bg)
  if y<1 or y>h then return end
  t.setCursorPos(1,y);if t.isColor()then t.setTextColor(fg or colors.white);t.setBackgroundColor(bg or colors.black)end
  t.write((s..string.rep(" ",w)):sub(1,w))
 end
 local total=baseline();for _,id in ipairs(S.ids)do total=total+math.max(S.progress[id]or 0,S.reports[id]and S.reports[id].done or 0)end
 row(1," ECLIPSE LUNA | 3x3 CHUNK CONVOY",colors.white,colors.blue)
 row(2,("%d / 135248 blocks (%.2f%%)"):format(total,100*total/135248),colors.lime)
 local phase=S.complete and"COMPLETE"or step().kind
 local cx,cz,cx2,cz2,nchunks
 if S.job<=#G.jobs then cx,cz,cx2,cz2,nchunks=G.bounds(S.origin,S.job,S.balanceFrom)end
 row(3,(" Wave %d/%d | %s %s"):format(math.min(S.job,#G.jobs),#G.jobs,phase,S.waitingRegion and("LOAD "..tostring(nchunks or 9).." CHUNKS / S")or(S.depotRequested and"RETURN QUEUED"or(S.active and""or"PAUSED"))),colors.yellow)
 if cx then row(4,(" Load %d chunks X%d-%d Z%d-%d"):format(nchunks,cx,cx2,cz,cz2),colors.cyan)else row(4," Final dock cleanup",colors.cyan)end
 for y=5,h-2 do row(y,"")end
 for i,id in ipairs(S.ids)do local p=S.reports[id]or{};local online=lastSeen[id]and os.clock()-lastSeen[id]<10
  local status=not online and"OFFLINE"or(S.acks[id]and"SYNC WAIT"or(p.status or"READY"))
  row(i+4,("%d [%d] %-13s %d"):format(i,id,status,p.done or 0),online and(status=="BLOCKED"and colors.red or colors.cyan)or colors.orange)
 end
 local id=selected or(S.lease and S.lease.id);local p=id and S.reports[id]
 if p then local y=13;row(y," GPS "..id..": "..C.pos(p.pos),colors.lightGray);y=y+1;local txt=tostring(p.detail or p.status);while#txt>0 and y<=h-2 do row(y,txt:sub(1,w),colors.orange);txt=txt:sub(w+1);y=y+1 end end
 row(h-1," [S] START / RESUME  [P] PAUSE  [R] STATUS",colors.white,colors.blue)
 row(h," [1-8] DETAILS | [0] DOCK | [D] RETURN",colors.lightGray)
end
local function refresh()draw(term);if mon then pcall(draw,mon)end end
local function controls()
 while true do local e,a,x,y=os.pullEvent()
  if e=="char"then a=a:lower();if a=="s"then command("start")elseif a=="p"then command("pause")elseif a=="d"then command("depot")elseif a=="r"then command("status")elseif a=="0"then selected=nil elseif tonumber(a)then selected=S.ids[tonumber(a)]end;refresh()
  elseif e=="mouse_click"then local _,h=term.getSize()
   if y==h and x>=26 then command("depot")elseif y==h-1 then if x<=19 then command("start")elseif x<=30 then command("pause")else command("status")end elseif y>=5 and y<=12 then selected=S.ids[y-4]end;refresh()
  elseif e=="monitor_touch"and mon then local _,h=mon.getSize();if y==h-1 then if x<=19 then command("start")elseif x<=30 then command("pause")else command("status")end elseif y==h and x>=26 then command("depot")elseif y>=5 and y<=12 then selected=S.ids[y-4]end;refresh()end
 end
end
local function receive()
 while true do local id,m,proto=rednet.receive()
  if proto==C.proto then handle(id,m)
  elseif proto==REMOTE then pcall(remoteHandle,id,m)end
 end
end
local function timer()while true do refresh();sleep(2)end end
if rawget(_G,"LUNA_GROUP_TEST")then return{onMessage=handle,state=function()return S end,command=command,remoteHandle=remoteHandle}end
parallel.waitForAny(receive,controls,timer)
