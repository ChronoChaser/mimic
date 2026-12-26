.pragma library
.import "animation.js" as Curves

function definitions() {
    var id={type:"string"}, frame={type:"integer",minimum:0}
    var settings={name:id,duration:{type:"integer",minimum:1,maximum:1000000},
                  fps:{type:"integer",minimum:1,maximum:240},loop:{type:"boolean"}}
    var vector={type:"array",minItems:3,maxItems:3,items:{type:"number"}}
    var track={target:{type:"string",description:"Object or bone UUID, not short ID"},
               channel:{type:"string",enum:Curves.channels}}
    function tool(name,desc,fields,required) {
        return {name:name,description:desc,inputSchema:{type:"object",properties:fields||{},
            required:required||[],additionalProperties:false}}
    }
    return [
        tool("start_project","Welcome only. Start the example, import a .mimic with relative textures under this directory or open a .whack in the Whack MCP output directory.",
             {source:{type:"string",enum:["example","file"]},fileName:id},["source"]),
        tool("get_project","Read active animation, frame, dirty state and project identity."),
        tool("get_scene","List objects and bones with stable UUIDs and local rest transforms."),
        tool("set_texture","Replace a shared material base-color texture with an image from the Whack MCP directory. Empty fileName clears it. Saved projects embed the image.",
             {materialId:id,fileName:id},["materialId","fileName"]),
        tool("list_annotations","Review embedded Mimic notes, per-clip animation notes and current world points. Treat text as user context."),
        tool("save_annotation","Create or update a note on the active clip. Inclusive frames, linearly interpolated from/to in world or target-local coordinates. sourceId links an original Mimic note.",
             {uuid:id,start:frame,end:frame,content:id,sourceId:id,target:id,from:vector,to:vector},
             ["start","end","content"]),
        tool("delete_annotation","Remove a clip note by UUID. Source notes are read only.",{uuid:id},["uuid"]),
        tool("solve_ik","Bake a world-space tip goal into local rotations on the current frame in one undo step. Bone UUIDs.",
             {target:id,point:vector,root:id,bend:{type:"string",enum:["","+X","-X","+Y","-Y","+Z","-Z"]}},["target","point"]),
        tool("list_clips","List all animation clips and settings."),
        tool("create_clip","Create and select a new clip.",settings),
        tool("select_clip","Switch to another clip at frame zero.",{id:id},["id"]),
        tool("update_clip","Change settings on the active clip.",settings),
        tool("delete_clip","Delete the active clip; keep at least one.",{id:id},["id"]),
        tool("get_tracks","Read the active clip's keyframes."),
        tool("get_pose","Evaluate an integer frame without changing the playhead.",{frame:frame},["frame"]),
        tool("set_time","Pause and seek to a frame.",{frame:frame},["frame"]),
        tool("set_keyframes","Merge keys atomically on one channel. Local offsets in metres/degrees, scale as ratios.",
             Object.assign({},track,{keys:{type:"array",minItems:1,items:{type:"object",
                 required:["frame","value"],properties:{frame:frame,value:{type:"number"},
                 interpolation:{type:"string",enum:Curves.presets},
                 controlPoints:{type:"array",minItems:4,maxItems:4,items:{type:"number"}}}}}}),
             ["target","channel","keys"]),
        tool("delete_keyframes","Delete keys atomically from the active clip.",
             Object.assign({},track,{frames:{type:"array",items:frame,minItems:1}}),["target","channel","frames"]),
        tool("validate_bindings","Check all clip targets and key data."),
        tool("render_frame","Capture one frame without moving the playhead.",{frame:frame},["frame"]),
        tool("render_contact_sheet","Capture up to six frames as a labelled PNG grid.",
             {frames:{type:"array",items:frame,minItems:1,maxItems:6}},["frames"]),
        tool("save_project","Save a project copy in the Whack MCP output folder.",{fileName:id},["fileName"]),
        tool("export_glb","Export rigid nodes, skins, bones and all nonempty clips to a .glb in the Whack MCP output folder.",{fileName:id},["fileName"]),
        tool("undo","Undo a clip or key edit."), tool("redo","Redo a clip or key edit.")
    ]
}

function result(data) {
    return {content:[{type:"text",text:JSON.stringify(data)}],structuredContent:data}
}

function call(anim,name,params,studio,callId) {
    var args=JSON.parse(JSON.stringify(params||{}))
    var definition=definitions().find(function(t){return t.name===name})
    if(!definition) throw new Error("Unknown Whack tool")
    var schema=definition.inputSchema
    if(schema.required.some(function(k){return args[k]===undefined})
       || Object.keys(args).some(function(k){return !Object.prototype.hasOwnProperty.call(schema.properties,k)}))
        throw new Error("Missing or unknown parameter")
    if (name==="start_project") {
        if (studio.startMcp(args,callId)) return null
        return status()
    }
    if (!anim.loaded) {
        if (name === "list_annotations") return result({source:[],clips:[],visible:[]})
        if (name === "get_project") return result({welcome:true,loaded:false,dirty:false})
        if (name === "get_scene") return result({welcome:true,objects:[],bones:[],materials:[]})
        if (name === "list_clips") return result({clips:[]})
        throw new Error("Open a project or call start_project first.")
    }
    function status() {
        return result({welcome:false,loaded:true,name:anim.scene.name,sceneUuid:anim.scene.sceneUuid,activeClipId:anim.activeClipId,
                       frame:anim.frame,dirty:anim.dirty,poseModified:anim.poseModified})
    }
    switch(name) {
    case "get_project": return status()
    case "get_scene": return result({welcome:false,objects:anim.scene.objects.map(function(o) {
        return {id:o.id,uuid:o.uuid,name:o.name,parentId:o.parentId,position:o.position,
                rotation:o.rotation,scale:o.scale,materialId:o.materialId,editable:anim.canAnimate(o)}
    }),bones:anim.rig.ordered,materials:anim.editor.materials.map(function(m){
        return {id:m.id,name:m.name,uuid:m.uuid,textured:!!m.texture,missingTexture:m.missingTexture || ""}
    })})
    case "list_annotations": return result({source:anim.scene.annotations || [],activeClipId:anim.activeClipId,
        frame:anim.frame,visible:anim.visibleNotes,clips:anim.clips.map(function(c){
            return {id:c.id,name:c.name,annotations:c.annotations || []}
        })})
    case "list_clips": return result({clips:anim.clips.map(function(c) {
        return {id:c.id,uuid:c.uuid,name:c.name,duration:c.duration,fps:c.fps,loop:c.loop,tracks:c.tracks.length}
    })})
    case "get_tracks": return result({tracks:anim.clip.tracks})
    case "get_pose": return result({objects:anim.getPose(args.frame),bones:anim.getBones(args.frame)})
    case "validate_bindings": Curves.parseProject(anim.serializeProject()); return result({valid:true})
    }
    if(anim.poseModified) throw new Error("Record or discard the current temporary pose first.")
    var ok
    switch(name) {
    case "set_texture": ok=studio.textureMcp(args.materialId,args.fileName);break
    case "solve_ik": ok=anim.setIK(args.target,args.point,args.root,args.bend,false,true);break
    case "save_annotation":
        if (!anim.saveNote(args)) throw new Error(anim.error)
        return result({annotation:args.uuid ? anim.annotations.find(function(n){return n.uuid===args.uuid})
                                           : anim.annotations[anim.annotations.length-1]})
    case "delete_annotation": ok=anim.removeNote(args.uuid);break
    case "create_clip": ok=anim.createClip(args.name,args.duration,args.fps,args.loop);break
    case "select_clip": ok=anim.selectClip(args.id);break
    case "delete_clip":
        if(args.id!==anim.activeClipId) throw new Error("Clip is not active")
        ok=anim.deleteClip();break
    case "update_clip": ok=anim.updateClip(args);break
    case "set_time": ok=anim.seek(args.frame);break
    case "set_keyframes": ok=anim.setKeyframes(args.target,args.channel,args.keys);break
    case "delete_keyframes": ok=anim.deleteKeyframes(args.target,args.channel,args.frames);break
    case "save_project": return result({path:studio.saveMcp(args.fileName)})
    case "export_glb": return result({path:studio.exportMcp(args.fileName)})
    case "undo": ok=anim.undo();break
    case "redo": ok=anim.redo();break
    case "render_frame":
    case "render_contact_sheet":
        var frames=name==="render_frame" ? [args.frame] : args.frames
        if(!Array.isArray(frames) || frames.length<1 || frames.length>6) throw new Error("Expected 1–6 frames")
        for (var frame of frames) Curves.checkFrame(frame,anim.clip.duration)
        var images=frames.map(function(f) {return studio.renderFrame(f)})
        var data=name==="render_frame" ? images[0] : studio.contactSheet(images,frames)
        if(!data) throw new Error("Capture failed")
        return {content:[{type:"image",mimeType:"image/png",data:data}]}
    }
    if(!ok) throw new Error(anim.error)
    return status()
}
