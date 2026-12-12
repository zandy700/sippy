# Sippy tutorial

Sippy runs Windows game stores and apps on your Mac. You add a store once, sign in inside it, and download and play your games there, the same way you would on a PC.

Everything you need day to day is on **Home** and, for Epic games, **Epic Games**. The **Advanced** section of the sidebar (**Bottles**, **Activity Log**, **Wine Settings**) is for troubleshooting.

## 1. Get Wine

Sippy uses Wine, a free component that runs Windows programs. The first time you open Sippy, Home shows **Welcome to Sippy**.

1. Click **Download Wine**. Sippy downloads a tested Wine build (about 260 MB), checks it, and starts using it. A progress bar shows each step, and **Cancel** stops the download.
2. If you already have Wine, click **I already have Wine…** instead and select it.

![Home on first launch, with the Welcome to Sippy card and the Download Wine button above the stores you can add](tutorial-images/en/get-wine.png)

## 2. Add a store

1. On Home, find your store under **Available to Add** and click **Add…**.
2. Under **Get the installer**, click **Download Installer**. If a store doesn’t offer that, click **Open the Download Page**, download the Windows version, then click **Choose the File…**.
3. Click **Install**. Sippy makes a bottle for the store (a separate Windows environment with its own C: drive) and opens the store’s Windows installer.
4. Follow the installer’s steps. When it finishes, the store moves to **Installed** on Home.

![The Add EA App window, with step 1 Get the installer and step 2 Install](tutorial-images/en/add-a-store.png)

To install into an existing bottle or change the bottle’s name, open **Options** in step 2.

## 3. Open a store and play

1. On Home, click **Open** on the store’s tile.
2. Sign in with the account that owns the game.
3. In the store’s **Library**, select the game and click **Install**. Keep the default install location.
4. When the download finishes, click **Play** in the store.

For Epic games, use **Epic Games** in the sidebar instead (section 4): Epic’s own launcher can’t install games under Wine.

![Home with Steam, Epic Games Store, and Ubisoft Connect installed, each with an Open button](tutorial-images/en/home.png)

While a store is running, its tile says **Running**, and Sippy waits for it before opening anything else. To close Steam completely, click **Quit Steam** on its tile, or choose **Quit Steam** from the tile’s **···** menu.

If a publisher launcher opens, sign in to the linked account there. For example, a Ubisoft game you own on Steam starts from the Steam library and may open Ubisoft Connect.

## 4. Play your Epic games

Epic’s Windows launcher can open under Wine, but it can’t install games there. Sippy talks to Epic through Legendary, a free and open-source Epic Games client, and runs the games with Wine.

1. Click **Epic Games** in the sidebar (or **Set Up…** in the Epic Games card on Home), then click **Set Up Epic Games**. Sippy downloads Legendary (about 15 MB) from GitHub and checks it before using it.
2. Click **Open Sign-In Page** and sign in to Epic in your browser. The page then shows a short block of text that includes **authorizationCode**. Copy the code (or the whole text), paste it into Sippy and click **Sign In**. A code works once and expires after a few minutes; if it’s refused, open the page again for a new one.
3. Your games appear under **In Your Library**. Click **Install…** and choose a folder (the default is Sippy’s **Games** folder). A progress bar shows the download, and **Cancel** stops it; installing again later continues where it stopped.
4. If a game is already on your Mac, for example from Epic’s launcher, choose **Import Existing Folder…** from the game’s **···** menu and select the game’s folder instead of downloading it again.
5. Click **Play**. Sippy signs in to Epic for the game and runs it in the bottle shown next to **Games run in** (it makes an **Epic Games** bottle the first time if there isn’t one). Installed Epic games also appear on Home under **Installed**.

Some games need a particular Wine. For example, DirectX 12 games such as GTA V Enhanced need a D3DMetal build. Open **Bottles**, select the bottle Epic games run in, and pick another build from the **Wine** menu.

Games with anti-cheat don’t run under Wine: GTA Online and games that use BattlEye or Easy Anti-Cheat will fail. Single-player games have the best chance.

To remove a game, choose **Uninstall…** from its **···** menu; this deletes its files, and it stays in your Epic library. **Sign Out…** is in the **···** menu next to your account name.

## 5. Install other Windows programs

1. On Home, under **Other Windows Programs**, click **Install from File…** (or choose **File → Install a Windows Program…**, ⌘O).
2. Click **Choose a File…** and pick the program’s Windows **.exe** or **.msi** installer, then click **Install**.
3. When setup finishes, the program appears under **Other Windows Programs** on Home. Its **Open** button runs the last program it ran.

If **Open** starts the installer again, choose **Run a Different Program…** from the **···** menu and pick the installed program’s **.exe**. Sippy remembers it for next time.

## 6. Change the language

Open **Sippy → Settings…** (⌘,) and choose **System Default**, **English**, or **简体中文**. Click **Restart Now** to switch right away. Store and app names stay as their publishers write them.

## If you get stuck

### Steam stays open after you close its window

Save and exit your game, then click **Quit Steam** on Steam’s tile. Sippy asks Windows Steam to exit and checks that its background processes have stopped.

### A store window is blank or frozen

Exit the store and open it again from Home. If it won’t close, click **Stop…** on its tile. Save any progress first: this closes every Windows program in that store’s bottle right away.

### Something else went wrong

Open **Activity Log** in the sidebar and click the log button in the toolbar to see what Wine reported. **Bottles** lists every bottle; select one to run a program in it, retry a setup that failed, or show its files in Finder.

### The game quits or shows an error after you click Play

Check that any required publisher launcher is signed in and that the store has finished its updates. Compatibility varies by game, and games with anti-cheat software often don’t work under Wine.
