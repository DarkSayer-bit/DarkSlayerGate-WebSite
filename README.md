# Vigie

Pare-feu réseau visuel pour macOS, en Swift / SwiftUI.
Vigie voit chaque connexion de chaque application, l'affiche en direct et te laisse
l'autoriser ou la bloquer.

> État : prototype de développement (phases 1 à 3). À tester **dans une machine virtuelle**,
> pas sur ton Mac principal.

## Ce qui marche déjà

- **Extension système** (Network Extension, `NEFilterDataProvider`) qui voit toutes les connexions.
- **Connexions en direct** : application (nom, icône, signature), domaine, IP, port, protocole,
  octets envoyés / reçus, mini-courbe d'activité, état.
- **Alerte « Autoriser / Bloquer »** pour toute connexion sortante inconnue : ce domaine,
  ses sous-domaines ou toute l'app ; une fois, 1 h, jusqu'à ce soir ou toujours ; par profil.
  Sans réponse en 30 s, la connexion est bloquée.
- **Règles** (SwiftData) : liste, activation, suppression, ajout manuel, règle « tout autoriser /
  tout bloquer » par app, menu contextuel sur chaque connexion.
- **Historique** et liste des connexions bloquées.
- **Profils** Maison / Travail / Wi-Fi public (une règle peut valoir pour un seul profil).
- **Barre de menus** : état, débit, profil, dernières connexions bloquées.

À venir : carte du monde, graphe app → serveurs, statistiques (phase 4), bascule
automatique de profil selon le Wi-Fi et export des règles (phase 5).

## Architecture

```
Vigie.app                       app SwiftUI (interface, règles SwiftData, alertes)
 └─ Contents/Library/SystemExtensions/
     └─ com.vigie.app.filter.systemextension   le filtre réseau (tourne en root)
Shared/                         modèles et protocoles XPC communs aux deux
```

L'app et l'extension se parlent par **XPC** (service Mach `VIGIEDEV00.com.vigie.filter.xpc`).
L'extension garde une copie des règles sur disque : elles restent appliquées quand l'app est
fermée. Si l'app est fermée, les connexions **inconnues** sont autorisées (pour ne jamais
couper le Mac) ; les règles « bloquer » restent actives.

Le projet Xcode `Vigie.xcodeproj` est versionné. Il est décrit par `project.yml`
([XcodeGen](https://github.com/yonaskolb/XcodeGen)) ; sans XcodeGen,
`python3 scripts/generate-xcodeproj.py .` le régénère avec les mêmes réglages.

## Pourquoi une VM, SIP désactivé, etc.

Les extensions réseau utilisent des droits (« entitlements ») réservés aux comptes
Apple Developer payants. Sans compte payant, macOS refuse de les lancer… sauf si on
désactive ses protections : **SIP** et la vérification des signatures (**AMFI**).
On le fait uniquement dans une VM jetable.

## 1. Préparer la VM (UTM)

1. Crée une VM macOS 14 ou plus récent dans UTM (virtualisation Apple). Fais un
   **instantané** une fois installée.
2. Démarre la VM en mode **récupération** (dans UTM : éteins la VM, puis démarre-la en
   choisissant « Boot into recovery mode » ; sinon maintiens le bouton d'alimentation).
3. Dans *Utilitaires › Terminal* :
   ```sh
   csrutil disable
   ```
   Confirme, puis redémarre normalement.
4. Dans le Terminal de la VM :
   ```sh
   sudo nvram boot-args="amfi_get_out_of_my_way=1"
   systemextensionsctl developer on
   ```
   Redémarre la VM.
5. Vérifie :
   ```sh
   csrutil status          # → disabled
   nvram boot-args         # → amfi_get_out_of_my_way=1
   systemextensionsctl developer   # → developer mode: on
   ```

> ⚠️ `amfi_get_out_of_my_way` désactive des protections importantes de macOS (et perturbe
> certaines autorisations de confidentialité). **Ne le fais jamais sur ton Mac principal.**
> Pour annuler : `sudo nvram -d boot-args`, puis `csrutil enable` en récupération.

## 2. Compiler

Il faut **Xcode 15 ou plus récent** (XcodeGen est facultatif). Tu peux compiler dans la VM, ou sur ton
Mac puis copier `Vigie.app` dans la VM (la compilation ne demande aucun réglage spécial).

```sh
git clone https://github.com/DarkSayer-bit/VigieNG.git
cd VigieNG
./scripts/build.sh             # → build/DerivedData/Build/Products/Debug/Vigie.app
```

Le script génère le projet, compile **sans** signer (Xcode refuserait), puis signe
l'extension et l'app en **ad-hoc** avec leurs entitlements.

Pour signer avec le certificat gratuit de ton Apple ID à la place (utile si macOS se plaint
de la signature) : ouvre Xcode › Réglages › Comptes, ajoute ton Apple ID, crée un certificat
« Apple Development », puis :

```sh
security find-identity -v -p codesigning          # copie le nom du certificat
VIGIE_SIGN_IDENTITY="Apple Development: toi@exemple.com (XXXXXXXXXX)" ./scripts/build.sh
```

Pour travailler dans Xcode : `open Vigie.xcodeproj`. Pour lancer, passe
quand même par le script (Xcode ne sait pas signer ces entitlements sans compte payant).

## 3. Installer et lancer (dans la VM)

```sh
./scripts/build.sh --install
```

(ou copie `Vigie.app` dans `/Applications` à la main, puis ouvre-la).

Ensuite, dans Vigie :

1. Clique sur **Installer l'extension** dans le bandeau jaune.
2. macOS affiche « Extension système bloquée » : ouvre **Réglages Système › Général ›
   Ouverture et extensions › Extensions réseau** (ou *Confidentialité et sécurité* selon la
   version) et autorise **Vigie**.
3. Accepte la demande **« Vigie souhaite filtrer le contenu réseau »**.
4. Le bandeau disparaît et « En direct » passe au vert.

Test rapide : dans le Terminal, `curl https://example.com`. Une alerte doit apparaître pour
`curl` → `example.com`. Clique sur **Bloquer** : la commande échoue. Relance-la : elle est
bloquée sans alerte (la règle apparaît dans *Règles*).

## Dépannage

```sh
# Journaux de l'app et de l'extension
log stream --level debug --predicate 'subsystem BEGINSWITH "com.vigie"'

# Journaux du système d'extensions
log stream --predicate 'process == "sysextd" OR process == "nehelper"'

# État des extensions installées
systemextensionsctl list
```

- **« Extension système : … code 8/9 »** (signature ou entitlements invalides) : vérifie
  l'étape 1 (`csrutil status`, `nvram boot-args`), essaie la signature Apple Development,
  et vérifie que l'app est bien dans `/Applications`.
- **L'app se ferme dès son lancement** : AMFI est encore actif (boot-args absents).
- **Tout est bloqué / plus d'Internet** : dans *Réglages*, choisis « Connexions inconnues :
  Autoriser », ou coupe l'interrupteur *Filtrage*. En dernier recours : *Réglages › Désinstaller
  l'extension*, ou supprime le filtre dans Réglages Système › Réseau › Filtres.
- **Changer les identifiants** (groupe d'apps, service Mach, bundle IDs) : tout est dans
  `project.yml`, section `settings`.

## Organisation du code

| Dossier | Contenu |
|---|---|
| `Shared/VigieShared.swift` | Modèles (`FlowEvent`, `FilterRule`…), évaluation des règles, protocoles XPC |
| `VigieFilter/` | Extension : `FilterDataProvider` (décisions), `FlowDescriber` (app source, domaine, IP), `IPCServer` (XPC), `RuleEngine` (règles sur disque) |
| `Vigie/Model/` | `AppModel` (état global), `ExtensionManager` (installation), `ProviderClient` (XPC), `AlertCenter` (alertes), `Persistence` (SwiftData) |
| `Vigie/Views/` | Interface SwiftUI fidèle aux maquettes |
| `scripts/build.sh` | Compilation + signature + installation |
