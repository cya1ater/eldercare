import express from 'express';
import { asyncHandler,sendOk } from '../lib/respond.js';
import { ApiError } from '../lib/errors.js';
import { dataCatalog,listData,createData,updateData,recordNotes,addRecordNote } from '../services/admin-data.js';
const router=express.Router();
router.get('/catalog',asyncHandler(async(req,res)=>sendOk(res,await dataCatalog())));
router.get('/:table',asyncHandler(async(req,res)=>sendOk(res,await listData(req.params.table,req.query))));
router.post('/:table',asyncHandler(async(req,res)=>sendOk(res,await createData(req.params.table,req.body?.values,req.user),201)));
router.patch('/:table',asyncHandler(async(req,res)=>sendOk(res,await updateData(req.params.table,req.body,req.user))));
router.get('/:table/notes',asyncHandler(async(req,res)=>{
  let key;try{key=JSON.parse(req.query.key);}catch{throw ApiError.badRequest('记录编号格式不正确');}
  sendOk(res,await recordNotes(req.params.table,key));
}));
router.post('/:table/notes',asyncHandler(async(req,res)=>sendOk(res,await addRecordNote(req.params.table,req.body,req.user),201)));
export default router;
