local K=require(game.ServerStorage.BuildKit)
local C={}
local RNG=Random.new(1912)
C.rng=RNG
C.BRICKS={Color3.fromRGB(158,70,52),Color3.fromRGB(138,58,44),Color3.fromRGB(176,88,62),Color3.fromRGB(122,52,42),Color3.fromRGB(150,80,60)}
C.ALT={Color3.fromRGB(120,130,150),Color3.fromRGB(214,196,160),Color3.fromRGB(96,104,122)}
C.LIT=Color3.fromRGB(255,206,120)
C.DARK=Color3.fromRGB(60,70,96)
C.TRIM=Color3.fromRGB(226,214,190)
C.ROOF=Color3.fromRGB(58,60,74)
local function P(parent,size,cf,color,props) return K.part(parent,size,cf,color,props) end
-- windows on one face. faceCf = cf at face centre, -Z pointing out
local function windows(m,faceCf,width,height,floorH,startY,cols)
  local floors=math.floor(height/floorH)
  for f=0,floors-1 do
    for c=1,cols do
      local x=-width/2+width*(c-0.5)/cols
      local lit=RNG:NextNumber()<0.72
      P(m,Vector3.new(1.6,2.4,0.3),faceCf*CFrame.new(x,startY+f*floorH+floorH*0.55,-0.1),lit and C.LIT or C.DARK,{Name="Window",Material=lit and Enum.Material.Neon or Enum.Material.Glass,CastShadow=false})
      P(m,Vector3.new(2.2,0.35,0.5),faceCf*CFrame.new(x,startY+f*floorH+floorH*0.55-1.4,-0.2),C.TRIM,{Name="Sill",CastShadow=false})
    end
  end
end
-- brick building. cf = ground CFrame, front = -Z
function C.building(parent,cf,w,d,floors,opts)
  opts=opts or {}
  local m=K.model(parent,opts.name or "Building")
  local fh=6
  local h=floors*fh
  local col=opts.color or (RNG:NextNumber()<0.82 and C.BRICKS[RNG:NextInteger(1,#C.BRICKS)] or C.ALT[RNG:NextInteger(1,#C.ALT)])
  P(m,Vector3.new(w,h,d),cf*CFrame.new(0,h/2,0),col,{Name="Wall",Material=Enum.Material.Brick})
  P(m,Vector3.new(w+0.6,1,d+0.6),cf*CFrame.new(0,0.5,0),Color3.fromRGB(110,104,100),{Name="Base",Material=Enum.Material.Concrete})
  -- floor bands
  for f=1,floors-1 do P(m,Vector3.new(w+0.3,0.4,d+0.3),cf*CFrame.new(0,f*fh,0),col:Lerp(Color3.new(0,0,0),0.18),{Name="Band",CastShadow=false}) end
  P(m,Vector3.new(w+1.2,1.2,d+1.2),cf*CFrame.new(0,h+0.6,0),C.TRIM,{Name="Cornice"})
  local cols=math.max(1,math.floor(w/4))
  local dcols=math.max(1,math.floor(d/4))
  windows(m,cf*CFrame.new(0,0,-d/2),w,h,fh,fh,cols) -- front (ground floor has the door)
  windows(m,cf*CFrame.new(0,0,d/2)*CFrame.Angles(0,math.pi,0),w,h,fh,0,cols)
  windows(m,cf*CFrame.new(w/2,0,0)*CFrame.Angles(0,-math.pi/2,0),d,h,fh,0,dcols)
  windows(m,cf*CFrame.new(-w/2,0,0)*CFrame.Angles(0,math.pi/2,0),d,h,fh,0,dcols)
  -- door + awning + lamp
  P(m,Vector3.new(3.2,4.6,0.4),cf*CFrame.new(0,2.3+0.5,-d/2-0.15),Color3.fromRGB(70,44,30),{Name="Door"})
  P(m,Vector3.new(4.2,0.5,0.6),cf*CFrame.new(0,5.2,-d/2-0.2),C.TRIM,{Name="DoorTrim"})
  local lampP=P(m,Vector3.new(0.8,0.8,0.8),cf*CFrame.new(2.4,4.2,-d/2-0.5),C.LIT,{Name="DoorLamp",Material=Enum.Material.Neon,CanCollide=false})
  local l=Instance.new("PointLight") l.Range=12 l.Brightness=0.8 l.Color=Color3.fromRGB(255,200,130) l.Parent=lampP
  if opts.sign then
    local b=P(m,Vector3.new(math.min(w-2,12),2.4,0.4),cf*CFrame.new(0,6.4,-d/2-0.35),opts.signColor or Color3.fromRGB(40,40,52),{Name="SignBoard"})
    local g=Instance.new("SurfaceGui") g.Face=Enum.NormalId.Front g.PixelsPerStud=40 g.Parent=b
    local t=Instance.new("TextLabel") t.Size=UDim2.fromScale(1,1) t.BackgroundTransparency=1 t.Text=opts.sign t.TextScaled=true t.Font=Enum.Font.FredokaOne t.TextColor3=Color3.fromRGB(255,230,170) t.Parent=g
    -- signs face -Z of the part: rotate so text faces outward
    b.CFrame=b.CFrame*CFrame.Angles(0,math.pi,0)
  end
  -- roof
  local style=opts.roof or ({"flat","gable","mansard","flat"})[RNG:NextInteger(1,4)]
  local top=h+1.2
  if style=="gable" then
    local rh=math.min(w,d)*0.35
    P(m,Vector3.new(d+1.4,rh,w/2+0.7),cf*CFrame.new(-(w/4+0.35),top+rh/2,0)*CFrame.Angles(0,math.rad(90),0),C.ROOF,{class="WedgePart",Name="Roof",Material=Enum.Material.Slate})
    P(m,Vector3.new(d+1.4,rh,w/2+0.7),cf*CFrame.new((w/4+0.35),top+rh/2,0)*CFrame.Angles(0,math.rad(-90),0),C.ROOF,{class="WedgePart",Name="Roof",Material=Enum.Material.Slate})
    for _,sz in {-1,1} do
      P(m,Vector3.new(0.6,rh,w/2),cf*CFrame.new(-w/4,top+rh/2,sz*d/2)*CFrame.Angles(0,math.rad(90),0),col,{class="WedgePart",Name="Gable",Material=Enum.Material.Brick})
      P(m,Vector3.new(0.6,rh,w/2),cf*CFrame.new(w/4,top+rh/2,sz*d/2)*CFrame.Angles(0,math.rad(-90),0),col,{class="WedgePart",Name="Gable",Material=Enum.Material.Brick})
    end
  elseif style=="mansard" then
    P(m,Vector3.new(w-1,3.5,d-1),cf*CFrame.new(0,top+1.75,0),C.ROOF,{Name="Mansard",Material=Enum.Material.Slate})
    for i=1,math.max(1,math.floor(w/6)) do
      local x=-w/2+w*(i-0.5)/math.max(1,math.floor(w/6))
      P(m,Vector3.new(1.8,1.8,0.3),cf*CFrame.new(x,top+1.9,-d/2+0.35),C.LIT,{Name="Dormer",Material=Enum.Material.Neon,CastShadow=false})
    end
  else
    for _,s in {{0,-d/2,w,0.6},{0,d/2,w,0.6},{-w/2,0,0.6,d},{w/2,0,0.6,d}} do P(m,Vector3.new(s[3],1.4,s[4]),cf*CFrame.new(s[1],top+0.7,s[2]),C.TRIM,{Name="Parapet"}) end
    if RNG:NextNumber()<0.5 then P(m,Vector3.new(3,2.5,3),cf*CFrame.new(w/4,top+1.25,d/4),Color3.fromRGB(90,90,100),{Name="RoofBox"}) end
  end
  P(m,Vector3.new(1.6,4,1.6),cf*CFrame.new(-w/3,top+2,d/3),col:Lerp(Color3.new(0,0,0),0.2),{Name="Chimney",Material=Enum.Material.Brick})
  return m,h
end
-- tall tower with setbacks, lit window columns and a crown
function C.tower(parent,cf,w,h,opts)
  opts=opts or {}
  local m=K.model(parent,"Tower")
  local col=opts.color or ({Color3.fromRGB(150,72,54),Color3.fromRGB(196,150,110),Color3.fromRGB(110,116,134),Color3.fromRGB(170,96,66)})[RNG:NextInteger(1,4)]
  local y=0
  local tiers={{w,h*0.6},{w*0.78,h*0.28},{w*0.56,h*0.12}}
  for ti,t in tiers do
    local tw,th=t[1],t[2]
    P(m,Vector3.new(tw,th,tw),cf*CFrame.new(0,y+th/2,0),col,{Name="Body",Material=ti==1 and Enum.Material.Brick or Enum.Material.Concrete})
    local n=math.max(2,math.floor(tw/3.2))
    for face=0,3 do
      local fcf=cf*CFrame.Angles(0,face*math.pi/2,0)*CFrame.new(0,0,-tw/2)
      for c=1,n do
        local x=-tw/2+tw*(c-0.5)/n
        P(m,Vector3.new(1.3,th-2,0.3),fcf*CFrame.new(x,y+th/2,-0.1),RNG:NextNumber()<0.8 and C.LIT or C.DARK,{Name="WindowStrip",Material=Enum.Material.Neon,CastShadow=false})
      end
      for f=3,th-1,3.5 do P(m,Vector3.new(tw+0.2,0.7,0.5),fcf*CFrame.new(0,y+f,-0.15),col:Lerp(Color3.new(0,0,0),0.15),{Name="Floor",CastShadow=false}) end
    end
    P(m,Vector3.new(tw+1,1,tw+1),cf*CFrame.new(0,y+th+0.5,0),C.TRIM,{Name="Ledge"})
    y+=th+1
  end
  local crown=opts.crown or ({"spire","dome","beacon"})[RNG:NextInteger(1,3)]
  if crown=="dome" then
    K.ball(m,(cf*CFrame.new(0,y+w*0.15,0)).Position,w*0.5,Color3.fromRGB(150,40,40),"Dome")
  elseif crown=="spire" then
    P(m,Vector3.new(1,h*0.18,1),cf*CFrame.new(0,y+h*0.09,0),Color3.fromRGB(200,200,210),{Name="Spire"})
  end
  local b=P(m,Vector3.new(1.4,1.4,1.4),cf*CFrame.new(0,y+(crown=="spire" and h*0.18 or w*0.4)+0.7,0),Color3.fromRGB(255,60,50),{Name="Beacon",Material=Enum.Material.Neon})
  local l=Instance.new("PointLight") l.Range=20 l.Brightness=1 l.Color=Color3.fromRGB(255,80,60) l.Parent=b
  return m
end
function C.tree(parent,x,z,s)
  local t=K.tree(parent,x,z,s,RNG:NextNumber()<0.5 and "pine" or nil)
  for _,p in t:GetDescendants() do if p:IsA("BasePart") and p.Name=="Leaves" then p.Color=p.Color:Lerp(Color3.fromRGB(20,70,45),0.45) end end
  return t
end
return C
