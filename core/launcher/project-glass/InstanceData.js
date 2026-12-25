.pragma library
function clone(value) { return JSON.parse(JSON.stringify(value)) }
function select(keys,key,toggle) {
    if(!toggle)return [key]
    var result=keys.slice(), index=result.indexOf(key)
    if(index<0)result.push(key);else result.splice(index,1)
    return result
}

function sidebarRows(cards,groups,collapsed,enabled) {
    var installed=cards.filter(function(c){return c.installed}), rows=[], used={}
    if(!enabled)return installed.map(function(c){var r=clone(c);r.type="instance";return r})
    function append(id,name,members) {
        if(!members.length)return
        rows.push({type:"header",key:"header:"+id,groupId:id,label:name,count:members.length})
        members.forEach(function(c){used[c.key]=true})
        if(collapsed.indexOf(id)>=0)return
        members.forEach(function(c){var r=clone(c);r.type="instance";rows.push(r)})
    }
    groups.forEach(function(g){append(g.id,g.name,installed.filter(function(c){return g.keys.indexOf(c.key)>=0 && !used[c.key]}))})
    append("ungrouped","Ungrouped",installed.filter(function(c){return !used[c.key]}))
    return rows
}
