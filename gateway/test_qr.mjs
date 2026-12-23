// Run with node --test gateway/test_qr.mjs. Exercise the browser script
// without a camera by controlling which image size the decoder can read.
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';
import test from 'node:test';
import {runInNewContext} from 'node:vm';

const context={drawImage(){},getImageData:(_x,_y,width,height)=>({width,height})};
const document={createElement:()=>({getContext:()=>context})};
const source=readFileSync(new URL('events.js',import.meta.url),'utf8');
const read=runInNewContext(source+'\nreadInvitationQR',{document});
const invitation='https://presenter.gkbj.org/a123';
const other='https://example.org/a123';
const picture={width:1080,height:1920};
const camera={videoWidth:1280,videoHeight:720};

function scan(image,results){
  const sizes=[];
  const value=read(image,(_,w,h)=>{
    const size=Math.max(w,h);
    sizes.push(size);
    return {data:results[size]};
  },value=>value===invitation);
  return [value,sizes];
}

test('photos keep readable small codes and retry only when detail is needed',()=>{
  assert.deepEqual(scan(picture,{640:invitation}),[invitation,[640]]);
  assert.deepEqual(scan(picture,{1600:invitation}),[invitation,[640,1600]]);
  assert.deepEqual(scan(picture,{640:other,1600:invitation}),[invitation,[640,1600]]);
  assert.deepEqual(scan({width:480,height:320},{}),[undefined,[480]]);
});

test('moving frames keep their resolution and retry only a competing code',()=>{
  assert.deepEqual(scan(camera,{720:invitation}),[invitation,[720]]);
  assert.deepEqual(scan(camera,{}),[undefined,[720]]);
  assert.deepEqual(scan(camera,{720:other,640:invitation}),[invitation,[720,640]]);
  assert.deepEqual(scan(camera,{720:other}),[other,[720,640]]);
});
