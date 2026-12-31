// A new scope, rehydration or verified question replaces the questions array.
// Only frozen arrays managed by the bridge are eligible for reuse.
const questionIndexes=new WeakMap();
function questionIndex(rows){
 if(questionIndexes.has(rows))return questionIndexes.get(rows);
 const names=new Map(),labels=new Map(),byId=new Map(),titles=new Map();
 function add(map,k,q){if(!k)return;if(!map.has(k))map.set(k,[]);map.get(k).push(q);}
 for(const q of rows){
  if(q.id)byId.set(q.id,q);
  if(q.scope!=='ORG_SPECIFIC')continue;
  add(titles,raw(q.name),q);
  if(q.deleted||q.archived||q.active===false)continue;
  add(names,q.name,q);
  for(const label of new Set([q.label,q.defaultLabel]))add(labels,label,q);
 }
 const index={names,labels,byId,titles};
 if(Object.isFrozen(rows))questionIndexes.set(rows,index);
 return index;
}
