# Portraits et salle des ventes par IA, sur processeur (torch, diffusers, transformers, accelerate). Usage : z.py texte ; z.py 512 8 tous ; z.py 512 8 salle,salle_adjuge ; z.py 512 8 clara:12 (autre tirage).
import sys,os,time,torch,gc,json
D=os.environ.get('PORTRAITS','/tmp/gens')  # dossier de travail
sys.path.insert(0,os.path.dirname(os.path.abspath(__file__)))
from liste import STYLE,G,SCENES
R=os.environ.get('MODELE','/tmp/dk/st')  # modèle Z-Image-Turbo (Docker Hub ai/z-image-turbo, tag safetensors), transformer converti en bf16
torch.set_num_threads(4); torch.set_grad_enabled(False)
from diffusers import ZImagePipeline,ZImageTransformer2DModel,AutoencoderKL,FlowMatchEulerDiscreteScheduler
B=torch.bfloat16
if sys.argv[1]=="texte":
    from transformers import AutoTokenizer,AutoModel
    tok=AutoTokenizer.from_pretrained(R+'/tokenizer'); te=AutoModel.from_pretrained(R+'/text_encoder',dtype=B,low_cpu_mem_usage=True)
    p=ZImagePipeline(scheduler=None,vae=None,text_encoder=te,tokenizer=tok,transformer=None)
    out={}
    for k,v in [(k,STYLE+v) for k,v in G.items()]+list(SCENES.items()):
        t=time.time(); e,_=p.encode_prompt(v,do_classifier_free_guidance=False,device='cpu'); out[k]=e; print(k,e[0].shape,round(time.time()-t,1),flush=True)
    torch.save(out,D+'/texte.pt')
else:
    import accelerate
    from safetensors import safe_open
    sz=int(sys.argv[1]); st=int(sys.argv[2]); ids=sys.argv[3].split(',') if sys.argv[3]!='tous' else list(G)
    E=torch.load(D+'/texte.pt')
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
        k,_,seed=a.partition(':'); o=f'{D}/out2/{k}.png'
        if os.path.exists(o) and not seed: continue
        t=time.time()
        im=p(prompt=None,prompt_embeds=E[k],height=sz if k in G else 880,width=sz if k in G else 1104,num_inference_steps=st,guidance_scale=0.,generator=torch.Generator().manual_seed(int(seed or 7)),
             callback_on_step_end=lambda q,i,ts,kw:(print(' pas',i,round(time.time()-t,1),flush=True),kw)[1]).images[0]
        os.makedirs(D+'/out2',exist_ok=True); im.save(o); print(k,'fait en',round(time.time()-t,1),flush=True)
