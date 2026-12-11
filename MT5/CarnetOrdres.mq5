//+------------------------------------------------------------------+
//|  CarnetOrdres.mq5 — Carnet d'ordres (profondeur de marché / DOM) |
//|                                                                  |
//|  Affiche sur le graphique les ordres en attente du broker :      |
//|   - en haut, les vendeurs (ask), du plus loin au plus proche     |
//|   - en bas, les acheteurs (bid), du plus proche au plus loin     |
//|   - une barre par niveau, proportionnelle au volume              |
//|   - cadre jaune = le plus gros niveau (« mur »)                  |
//|   - en bas : pression acheteurs / vendeurs en %                  |
//|                                                                  |
//|  Données : MarketBookAdd / MarketBookGet. Si le broker ne fournit|
//|  pas la profondeur pour ce symbole, un message l'indique.        |
//+------------------------------------------------------------------+
#property copyright   "Ewan"
#property version     "1.00"
#property description "Carnet d'ordres (DOM) affiché sur le graphique"
#property indicator_chart_window
#property indicator_plots 0

input int    InpLevels   = 10;               // Niveaux affichés de chaque côté
input int    InpX        = 20;               // Position X (pixels depuis la gauche)
input int    InpY        = 30;               // Position Y (pixels depuis le haut)
input int    InpFontSize = 9;                // Taille du texte
input int    InpRefreshMs= 250;              // Rafraîchissement (ms)
input color  InpBuyCol   = C'57,211,83';     // Acheteurs (bid)
input color  InpSellCol  = C'178,103,230';   // Vendeurs (ask)
input color  InpWallCol  = C'255,212,0';     // Cadre du plus gros niveau
input color  InpTextCol  = clrWhite;         // Texte
input color  InpBgCol    = C'18,18,18';      // Fond

const string PFX = "CDO_";
bool   g_subscribed = false;
bool   g_dirty      = true;

// Colonnes du tableau (pixels)
int W_VOL = 90, W_PRICE = 90, ROW_H = 18, HEAD_H = 22;

//+------------------------------------------------------------------+
int OnInit()
{
   ROW_H  = InpFontSize * 2 + 2;
   HEAD_H = ROW_H + 4;
   g_subscribed = MarketBookAdd(_Symbol);
   EventSetMillisecondTimer(MathMax(50, InpRefreshMs));
   Draw();
   return INIT_SUCCEEDED;
}

void OnDeinit(const int reason)
{
   EventKillTimer();
   if(g_subscribed) MarketBookRelease(_Symbol);
   ObjectsDeleteAll(0, PFX);
   ChartRedraw();
}

int OnCalculate(const int rates_total, const int prev_calculated, const int begin, const double &price[])
{
   return rates_total;
}

// Le carnet peut changer des dizaines de fois par seconde : on note juste qu'il a bougé,
// le dessin se fait au rythme du timer.
void OnBookEvent(const string &symbol)
{
   if(symbol == _Symbol) g_dirty = true;
}

void OnTimer()
{
   if(!g_subscribed) g_subscribed = MarketBookAdd(_Symbol);
   if(g_dirty) Draw();
}

//+------------------------------------------------------------------+
//| Outils d'affichage                                               |
//+------------------------------------------------------------------+
void Rect(const string name, int x, int y, int w, int h, color bg, color border)
{
   string n = PFX + name;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_RECTANGLE_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_BORDER_TYPE, BORDER_FLAT);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
      ObjectSetInteger(0, n, OBJPROP_BACK, false);
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_XSIZE, MathMax(1, w));
   ObjectSetInteger(0, n, OBJPROP_YSIZE, MathMax(1, h));
   ObjectSetInteger(0, n, OBJPROP_BGCOLOR, bg);
   ObjectSetInteger(0, n, OBJPROP_COLOR, border);
}

void Text(const string name, int x, int y, const string txt, color c, ENUM_ANCHOR_POINT anchor)
{
   string n = PFX + name;
   if(ObjectFind(0, n) < 0)
   {
      ObjectCreate(0, n, OBJ_LABEL, 0, 0, 0);
      ObjectSetInteger(0, n, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
      ObjectSetInteger(0, n, OBJPROP_HIDDEN, true);
      ObjectSetString(0, n, OBJPROP_FONT, "Consolas");
   }
   ObjectSetInteger(0, n, OBJPROP_XDISTANCE, x);
   ObjectSetInteger(0, n, OBJPROP_YDISTANCE, y);
   ObjectSetInteger(0, n, OBJPROP_ANCHOR, anchor);
   ObjectSetInteger(0, n, OBJPROP_FONTSIZE, InpFontSize);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
}

string FmtVol(double v)
{
   if(v <= 0)            return "";
   if(v >= 1000000)      return DoubleToString(v / 1000000.0, 1) + "M";
   if(v >= 1000)         return DoubleToString(v / 1000.0, 1) + "K";
   if(v == MathFloor(v)) return DoubleToString(v, 0);
   return DoubleToString(v, 2);
}

// Mélange deux couleurs (a = part de la première)
color Blend(color c1, color c2, double a)
{
   int r = (int)MathRound(((c1 & 0xFF))         * a + ((c2 & 0xFF))         * (1 - a));
   int g = (int)MathRound(((c1 >> 8) & 0xFF)    * a + ((c2 >> 8) & 0xFF)    * (1 - a));
   int b = (int)MathRound(((c1 >> 16) & 0xFF)   * a + ((c2 >> 16) & 0xFF)   * (1 - a));
   return (color)(r | (g << 8) | (b << 16));
}

double BookVol(const MqlBookInfo &b)
{
   return b.volume_real > 0 ? b.volume_real : (double)b.volume;
}

//+------------------------------------------------------------------+
//| Dessin du carnet                                                 |
//+------------------------------------------------------------------+
void Draw()
{
   g_dirty = false;
   int W = W_VOL * 2 + W_PRICE;
   int x0 = InpX, y0 = InpY;
   int nRows = InpLevels * 2;

   MqlBookInfo book[];
   bool ok = g_subscribed && MarketBookGet(_Symbol, book) && ArraySize(book) > 0;

   // Séparer vendeurs et acheteurs
   double askP[], askV[], bidP[], bidV[];
   int nA = 0, nB = 0;
   if(ok)
   {
      int n = ArraySize(book);
      ArrayResize(askP, n); ArrayResize(askV, n);
      ArrayResize(bidP, n); ArrayResize(bidV, n);
      for(int i = 0; i < n; i++)
      {
         if(book[i].type == BOOK_TYPE_SELL || book[i].type == BOOK_TYPE_SELL_MARKET)
         { askP[nA] = book[i].price; askV[nA] = BookVol(book[i]); nA++; }
         else if(book[i].type == BOOK_TYPE_BUY || book[i].type == BOOK_TYPE_BUY_MARKET)
         { bidP[nB] = book[i].price; bidV[nB] = BookVol(book[i]); nB++; }
      }
      ok = (nA + nB) > 0;
   }

   // Fond + titre
   int H = HEAD_H + nRows * ROW_H + 4 + ROW_H * 2 + 6;
   Rect("bg", x0, y0, W, H, InpBgCol, C'60,60,60');

   if(!ok)
   {
      for(int r = 0; r < nRows; r++) ClearRow(r);
      ObjectDelete(0, PFX + "sep");
      Text("title", x0 + 8, y0 + 4, "CARNET " + _Symbol, InpTextCol, ANCHOR_LEFT_UPPER);
      Text("msg1", x0 + 8, y0 + HEAD_H + 4, "Carnet indisponible.", InpSellCol, ANCHOR_LEFT_UPPER);
      Text("msg2", x0 + 8, y0 + HEAD_H + 4 + ROW_H, "Ton broker ne fournit pas", InpTextCol, ANCHOR_LEFT_UPPER);
      Text("msg3", x0 + 8, y0 + HEAD_H + 4 + ROW_H * 2, "la profondeur de marché", InpTextCol, ANCHOR_LEFT_UPPER);
      Text("msg4", x0 + 8, y0 + HEAD_H + 4 + ROW_H * 3, "pour ce symbole.", InpTextCol, ANCHOR_LEFT_UPPER);
      Text("pres", x0 + 8, y0 + HEAD_H + nRows * ROW_H + 8, "", InpTextCol, ANCHOR_LEFT_UPPER);
      Rect("presB", x0 + 8, y0, 1, 1, InpBgCol, InpBgCol);
      Rect("presS", x0 + 8, y0, 1, 1, InpBgCol, InpBgCol);
      ChartRedraw();
      return;
   }
   ObjectsDeleteAll(0, PFX + "msg");

   // Vendeurs : le tableau du broker est trié du prix le plus haut au plus bas,
   // donc les asks les plus proches du prix sont à la fin de la liste des asks.
   int showA = MathMin(nA, InpLevels);
   int showB = MathMin(nB, InpLevels);
   double maxV = 0, totA = 0, totB = 0;
   for(int i = nA - showA; i < nA; i++) { maxV = MathMax(maxV, askV[i]); totA += askV[i]; }
   for(int i = 0; i < showB; i++)       { maxV = MathMax(maxV, bidV[i]); totB += bidV[i]; }

   double bestAsk = nA > 0 ? askP[nA - 1] : SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bestBid = nB > 0 ? bidP[0]      : SymbolInfoDouble(_Symbol, SYMBOL_BID);
   Text("title", x0 + 8, y0 + 4, "CARNET " + _Symbol + "   spread " + DoubleToString(bestAsk - bestBid, _Digits), InpTextCol, ANCHOR_LEFT_UPPER);

   int yRows = y0 + HEAD_H;

   // Lignes vendeurs : les InpLevels premières lignes, la plus proche juste au-dessus des acheteurs
   for(int r = 0; r < InpLevels; r++)
   {
      int k = nA - InpLevels + r;   // index dans askP (lignes vides si pas assez de niveaux)
      if(k < nA - showA || k < 0) { ClearRow(r); continue; }
      DrawRow(r, yRows + r * ROW_H, askP[k], askV[k], maxV, false);
   }
   // Lignes acheteurs
   for(int r = 0; r < InpLevels; r++)
   {
      int row = InpLevels + r;
      if(r >= showB) { ClearRow(row); continue; }
      DrawRow(row, yRows + row * ROW_H, bidP[r], bidV[r], maxV, true);
   }

   // Séparation entre vendeurs et acheteurs
   Rect("sep", x0 + 2, yRows + InpLevels * ROW_H - 1, W - 4, 2, C'90,90,90', C'90,90,90');

   // Pression acheteurs / vendeurs
   double tot = totA + totB;
   int pctB = tot > 0 ? (int)MathRound(totB / tot * 100) : 50;
   int yP = yRows + nRows * ROW_H + 6;
   Text("pres", x0 + 8, yP, "Acheteurs " + IntegerToString(pctB) + "%   Vendeurs " + IntegerToString(100 - pctB) + "%",
        pctB >= 50 ? InpBuyCol : InpSellCol, ANCHOR_LEFT_UPPER);
   int barW = W - 16;
   int wB = (int)MathRound(barW * pctB / 100.0);
   Rect("presB", x0 + 8, yP + ROW_H, wB, ROW_H / 2, InpBuyCol, InpBuyCol);
   Rect("presS", x0 + 8 + wB, yP + ROW_H, barW - wB, ROW_H / 2, InpSellCol, InpSellCol);

   ChartRedraw();
}

// Une ligne : [volume acheteur | prix | volume vendeur], barre proportionnelle au volume
void DrawRow(int r, int y, double price, double vol, double maxV, bool isBid)
{
   string id = "r" + IntegerToString(r);
   int x0 = InpX;
   bool wall = (maxV > 0 && vol >= maxV);
   Rect(id + "bg", x0 + 2, y + 1, W_VOL * 2 + W_PRICE - 4, ROW_H - 2, InpBgCol, wall ? InpWallCol : InpBgCol);

   int barMax = W_VOL - 6;
   int w = maxV > 0 ? (int)MathRound(barMax * vol / maxV) : 1;
   color barCol = isBid ? InpBuyCol : InpSellCol;
   color dim    = Blend(barCol, InpBgCol, 0.55);   // barre plus sombre pour que le texte reste lisible
   if(isBid)   // barre qui part du prix vers la gauche
      Rect(id + "bar", x0 + W_VOL - w, y + 3, w, ROW_H - 6, dim, dim);
   else        // barre qui part du prix vers la droite
      Rect(id + "bar", x0 + W_VOL + W_PRICE, y + 3, w, ROW_H - 6, dim, dim);

   Text(id + "p",  x0 + W_VOL + W_PRICE / 2, y + ROW_H / 2, DoubleToString(price, _Digits), isBid ? InpBuyCol : InpSellCol, ANCHOR_CENTER);
   Text(id + "vb", x0 + W_VOL - 6,           y + ROW_H / 2, isBid ? FmtVol(vol) : "", InpTextCol, ANCHOR_RIGHT);
   Text(id + "va", x0 + W_VOL + W_PRICE + 6, y + ROW_H / 2, isBid ? "" : FmtVol(vol), InpTextCol, ANCHOR_LEFT);
}

void ClearRow(int r)
{
   string id = PFX + "r" + IntegerToString(r);
   ObjectDelete(0, id + "bg");
   ObjectDelete(0, id + "bar");
   ObjectDelete(0, id + "p");
   ObjectDelete(0, id + "vb");
   ObjectDelete(0, id + "va");
}
//+------------------------------------------------------------------+
