// Exercise real shader compilation failure under a borrowed frame. Leave
// the valid vertex shader allocated and let the fatal page path reclaim it.
import {readFileSync,writeFileSync} from 'node:fs'
import assert from 'node:assert/strict'

function check() {
  const gl=WebGL2RenderingContext.prototype
  const shader=gl.shaderSource, drop=gl.deleteShader
  let fault, released=0
  try {
    gl.shaderSource=function(obj,source) {
      const fragment=this.getShaderParameter(obj,this.SHADER_TYPE)===this.FRAGMENT_SHADER
      return shader.call(this,obj,fragment?'invalid':source)
    }
    gl.deleteShader=function(obj) {
      released++
      return drop.call(this,obj)
    }
    try { $boot() } catch(e) { fault=e }
  } finally {
    gl.shaderSource=shader
    gl.deleteShader=drop
  }
  if(!fault?.message.includes('shader compile:') || !$closed || released!==2)
    throw Error('failed to retire both shaders '+released+' '+fault)
  if(M['GLHost.claimGL']('one',false,false)!==0n)throw Error('reopened after trap')
  document.body.textContent='Shader trap cleaned up.'
}

const path=process.argv[2]
const html=readFileSync(path,'utf8')
const src=html.match(/data:text\/javascript;base64,([^"]+)/)[1]
const program=Buffer.from(src,'base64').toString()
const marker="if(document.readyState==='loading')"
assert.equal(program.split(marker).length,2)
const test=program.split(marker)[0]+';('+check+')()'
writeFileSync(path,html.replace(src,Buffer.from(test).toString('base64')))
