import sys,os,time,torch,gc,json
sys.path.insert(0,'/tmp/gens')
from liste2 import STYLE,G,SCENES
R='/tmp/dk/st'; torch.set_num_threads(4); torch.set_grad_enabled(False)
from diffusers import ZImagePipeline,ZImageTransformer2DModel,AutoencoderKL,FlowMatchEulerDiscreteScheduler
B=torch.bfloat16
if sys.argv[1]=="texte":
    from transformers import AutoTokenizer,AutoModel
    tok=AutoTokenizer.from_pretrained(R+'/tokenizer'); te=AutoModel.from_pretrained(R+'/text_encoder',dtype=B,low_cpu_mem_usage=True)
    p=ZImagePipeline(scheduler=None,vae=None,text_encoder=te,tokenizer=tok,transformer=None)
    out={}
    for k,v in [(k,STYLE+v) for k,v in G.items()]+list(SCENES.items()):
        t=time.time(); e,_=p.encode_prompt(v,do_classifier_free_guidance=False,device='cpu'); out[k]=e; print(k,e[0].shape,round(time.time()-t,1),flush=True)
    torch.save(out,'/tmp/gens/texte2.pt')
else:
    import accelerate
    from safetensors import safe_open
    sz=int(sys.argv[1]); st=int(sys.argv[2]); ids=sys.argv[3].split(',') if sys.argv[3]!='tous' else list(G)+list(SCENES)
    E=torch.load('/tmp/gens/texte2.pt')
    with accelerate.init_empty_weights(): tr=ZImageTransformer2DModel.from_config(json.load(open(R+'/transformer/config.json')))
    idx=json.load(open(R+'/transformer/diffusion_pytorch_model.safetensors.index.json'))['weight_map']
    from accelerate.utils import set_module_tensor_to_device as S
    for f in sorted(set(idx.values())):
        with safe_open(R+'/transformer/'+f,'pt') as h:
            for k in h.keys(): S(tr,k,'cpu',value=h.get_tensor(k).to(B),dtype=B)
        gc.collect(); print('chargé',f,flush=True)
    vae=AutoencoderKL.from_pretrained(R+'/vae',torch_dtype=torch.float32)
    p=ZImagePipeline(scheduler=FlowMatchEulerDiscreteScheduler.from_pretrained(R+'/scheduler'),vae=vae,text_encoder=None,tokenizer=None,transformer=tr.eval())
    for a in ids:
        k,_,seed=a.partition(':'); o=f'/tmp/gens/out3/{k}.png'
        if os.path.exists(o) and not seed: continue
        t=time.time()
        im=p(prompt=None,prompt_embeds=E[k],height=sz if k in G else 576,width=sz if k in G else 800,num_inference_steps=st,guidance_scale=0.,generator=torch.Generator().manual_seed(int(seed or 7)),
             callback_on_step_end=lambda q,i,ts,kw:(print(' pas',i,round(time.time()-t,1),flush=True),kw)[1]).images[0]
        os.makedirs('/tmp/gens/out3',exist_ok=True); im.save(o); print(k,'fait en',round(time.time()-t,1),flush=True)
