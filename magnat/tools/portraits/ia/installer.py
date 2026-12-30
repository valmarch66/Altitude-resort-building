# Installe les images validées dans le jeu : <dossier de travail>/out2/*.png vers assets/people et assets/auction, en webp.
import os,glob
from PIL import Image
D=os.environ.get('PORTRAITS','/tmp/gens')
A=os.path.join(os.path.dirname(os.path.abspath(__file__)),'../../../assets')
for f in sorted(glob.glob(D+'/out2/*.png')):
    k=os.path.basename(f)[:-4]
    d='auction' if k.startswith('salle') else 'people'
    im=Image.open(f).convert('RGB')
    if d=='auction': im=im.crop((170,80,970,720)).resize((1100,880),Image.LANCZOS)
    else: im=im.crop((24,0,488,464))\
        .point([round(255*(i/255)**0.84) for i in range(256)]*3)  # visage un peu plus grand et plus clair, lisible en petit
    im.save(f'{A}/{d}/{k}.webp',quality=90,method=6)
