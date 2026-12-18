// Instrument ordinary score loops without changing text in strings, comments or ABC literals.
// A cooperative limit helps with mistakes. Only run reviewed scripts.
function runScore(source) {
  const tree = acorn.parse(source, {ecmaVersion:2022,sourceType:"script",allowReturnOutsideFunction:true});
  const start = Date.now.bind(Date);
  const deadline = start()+3000;
  let ticks=0;
  const check=()=>{if((++ticks & 1023)===0 && start()>deadline)throw new Error("脚本运行超时 / Score timed out");};
  const name="check_"+uuid().replaceAll("-","");
  const insert=[];
  function record(node) {
    if(!node || typeof node !=="object")return;
    if(["WhileStatement","DoWhileStatement","ForStatement","ForInStatement","ForOfStatement","FunctionExpression","FunctionDeclaration","ArrowFunctionExpression"].includes(node.type)){
      const body=node.body;
      if(body.type==="BlockStatement") insert.push([body.start+1,name+"();"]);
      else if(node.type!=="ArrowFunctionExpression"){
        insert.push([body.start,"{"+name+"();"],[body.end,"}"]);
      }
    }
    for(const key of Object.keys(node)) if(typeof node[key]==="object") record(node[key]);
  }
  record(tree);
  insert.sort((a,b)=>a[0]-b[0]);
  let cursor=0;
  const parts=['"use strict";\n'];
  for(const [where,code] of insert){
    parts.push(source.slice(cursor,where),code);
    cursor=where;
  }
  parts.push(source.slice(cursor));
  const execute=new Function(name,parts.join(""));
  execute(check);
}
