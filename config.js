const $=id=>document.getElementById(id);
function enabled(v){$('manager').disabled=!v;$('ochrona').disabled=!v}
window.rengerSetup.read().then(v=>{if(v){$('url').value=v;enabled(true)}});
$('url').oninput=()=>enabled(false);
$('save').onclick=async()=>{try{await window.rengerSetup.save($('url').value);$('msg').textContent='Zapisano adres. Wybierz moduł.';enabled(true)}catch(e){$('msg').textContent='Nieprawidłowy adres HTTPS.';enabled(false)}};
for(const role of ['manager','ochrona'])$(role).onclick=()=>window.rengerSetup.open(role).catch(()=>{$('msg').textContent='Nie udało się otworzyć portalu.'});
