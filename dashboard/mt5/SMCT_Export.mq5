//+------------------------------------------------------------------+
//| SMCT_Export.mq5                                                  |
//| Exporte l'etat reel du compte pour le tableau de bord SMCT.      |
//| NE PASSE AUCUN ORDRE : lecture seule.                            |
//| Ecrit MQL5/Files/SMCT/state.json toutes les InpSeconds secondes. |
//+------------------------------------------------------------------+
#property strict
#property version   "1.00"
#property description "Export lecture seule pour le tableau de bord SMCT (aucun trade)."

input string InpSymbol   = "XAUUSD"; // Symbole du graphique du tableau
input int    InpSeconds  = 2;        // Frequence d'ecriture (s)
input int    InpCandles  = 90;       // Bougies M15 exportees
input int    InpDays     = 14;       // Historique des trades (jours)

int hATR=INVALID_HANDLE;

string Esc(string s)
{
   StringReplace(s,"\\","\\\\");
   StringReplace(s,"\"","\\\"");
   StringReplace(s,"\n"," ");
   StringReplace(s,"\r"," ");
   StringReplace(s,"\t"," ");
   return s;
}
string D(double v,int d=2){ return DoubleToString(v,d); }
string Q(string s){ return "\""+Esc(s)+"\""; }

int OnInit()
{
   EventSetTimer(MathMax(1,InpSeconds));
   SymbolSelect(InpSymbol,true);
   hATR=iATR(InpSymbol,PERIOD_M15,14);
   WriteState();
   return(INIT_SUCCEEDED);
}
void OnDeinit(const int reason){ EventKillTimer(); if(hATR!=INVALID_HANDLE) IndicatorRelease(hATR); }
void OnTimer(){ WriteState(); }

string Account()
{
   return "{\"login\":"+IntegerToString(AccountInfoInteger(ACCOUNT_LOGIN))+
          ",\"balance\":"+D(AccountInfoDouble(ACCOUNT_BALANCE))+
          ",\"equity\":"+D(AccountInfoDouble(ACCOUNT_EQUITY))+
          ",\"profit\":"+D(AccountInfoDouble(ACCOUNT_PROFIT))+
          ",\"free\":"+D(AccountInfoDouble(ACCOUNT_MARGIN_FREE))+
          ",\"cur\":"+Q(AccountInfoString(ACCOUNT_CURRENCY))+
          ",\"trade_ok\":"+(TerminalInfoInteger(TERMINAL_TRADE_ALLOWED)?"true":"false")+"}";
}

string Candles(int dg)
{
   MqlRates r[];
   ArraySetAsSeries(r,false);
   int n=CopyRates(InpSymbol,PERIOD_M15,0,InpCandles,r);
   string s="[";
   for(int i=0;i<n;i++)
   {
      if(i>0) s+=",";
      s+="["+IntegerToString((long)r[i].time)+","+D(r[i].open,dg)+","+D(r[i].high,dg)+","+D(r[i].low,dg)+","+D(r[i].close,dg)+"]";
   }
   return s+"]";
}

string Levels(int dg)
{
   double pdh=iHigh(InpSymbol,PERIOD_D1,1), pdl=iLow(InpSymbol,PERIOD_D1,1);
   double pwh=iHigh(InpSymbol,PERIOD_W1,1), pwl=iLow(InpSymbol,PERIOD_W1,1);
   double d1o=iOpen(InpSymbol,PERIOD_D1,0);
   // Session Asie : de minuit (heure serveur) a 08:00 serveur, aujourd'hui
   datetime day=iTime(InpSymbol,PERIOD_D1,0);
   double ah=0, al=0;
   MqlRates r[];
   int n=CopyRates(InpSymbol,PERIOD_M15,day,day+8*3600,r);
   for(int i=0;i<n;i++){ if(ah==0||r[i].high>ah) ah=r[i].high; if(al==0||r[i].low<al) al=r[i].low; }
   double atr=0, b[];
   if(hATR!=INVALID_HANDLE && CopyBuffer(hATR,0,1,1,b)==1) atr=b[0];
   return "{\"pdh\":"+D(pdh,dg)+",\"pdl\":"+D(pdl,dg)+",\"pwh\":"+D(pwh,dg)+",\"pwl\":"+D(pwl,dg)+
          ",\"asiah\":"+D(ah,dg)+",\"asial\":"+D(al,dg)+",\"d1open\":"+D(d1o,dg)+",\"atr\":"+D(atr,dg)+"}";
}

string Positions()
{
   string s="[";
   int k=0;
   for(int i=0;i<PositionsTotal();i++)
   {
      ulong tk=PositionGetTicket(i);
      if(tk==0 || !PositionSelectByTicket(tk)) continue;
      string sym=PositionGetString(POSITION_SYMBOL);
      int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
      if(k++>0) s+=",";
      s+="{\"tk\":"+IntegerToString((long)tk)+
         ",\"sym\":"+Q(sym)+
         ",\"side\":"+(PositionGetInteger(POSITION_TYPE)==POSITION_TYPE_BUY?"1":"-1")+
         ",\"vol\":"+D(PositionGetDouble(POSITION_VOLUME))+
         ",\"open\":"+D(PositionGetDouble(POSITION_PRICE_OPEN),dg)+
         ",\"sl\":"+D(PositionGetDouble(POSITION_SL),dg)+
         ",\"tp\":"+D(PositionGetDouble(POSITION_TP),dg)+
         ",\"cur\":"+D(PositionGetDouble(POSITION_PRICE_CURRENT),dg)+
         ",\"profit\":"+D(PositionGetDouble(POSITION_PROFIT)+PositionGetDouble(POSITION_SWAP))+
         ",\"magic\":"+IntegerToString(PositionGetInteger(POSITION_MAGIC))+
         ",\"time\":"+IntegerToString(PositionGetInteger(POSITION_TIME))+
         ",\"cmt\":"+Q(PositionGetString(POSITION_COMMENT))+"}";
   }
   return s+"]";
}

string Deals()
{
   datetime from=TimeCurrent()-InpDays*86400;
   if(!HistorySelect(from,TimeCurrent()+86400)) return "[]";
   int n=HistoryDealsTotal();
   string s="[";
   int k=0;
   for(int i=0;i<n;i++)
   {
      ulong d=HistoryDealGetTicket(i);
      if(d==0) continue;
      long typ=HistoryDealGetInteger(d,DEAL_TYPE);
      if(typ==DEAL_TYPE_BALANCE || typ==DEAL_TYPE_CREDIT)
      {
         if(k++>0) s+=",";
         s+="{\"kind\":\"balance\",\"time\":"+IntegerToString(HistoryDealGetInteger(d,DEAL_TIME))+
            ",\"profit\":"+D(HistoryDealGetDouble(d,DEAL_PROFIT))+"}";
         continue;
      }
      long ent=HistoryDealGetInteger(d,DEAL_ENTRY);
      if(ent!=DEAL_ENTRY_OUT && ent!=DEAL_ENTRY_OUT_BY && ent!=DEAL_ENTRY_INOUT) continue;
      string sym=HistoryDealGetString(d,DEAL_SYMBOL);
      int dg=(int)SymbolInfoInteger(sym,SYMBOL_DIGITS);
      long pid=HistoryDealGetInteger(d,DEAL_POSITION_ID);
      // retrouver le prix et l'heure d'entree de la position
      double inPx=0; long inT=0; long magic=HistoryDealGetInteger(d,DEAL_MAGIC);
      for(int j=0;j<n;j++)
      {
         ulong e=HistoryDealGetTicket(j);
         if(e==0) continue;
         if(HistoryDealGetInteger(e,DEAL_POSITION_ID)==pid && HistoryDealGetInteger(e,DEAL_ENTRY)==DEAL_ENTRY_IN)
         { inPx=HistoryDealGetDouble(e,DEAL_PRICE); inT=HistoryDealGetInteger(e,DEAL_TIME); magic=HistoryDealGetInteger(e,DEAL_MAGIC); break; }
      }
      double pl=HistoryDealGetDouble(d,DEAL_PROFIT)+HistoryDealGetDouble(d,DEAL_SWAP)+HistoryDealGetDouble(d,DEAL_COMMISSION)+HistoryDealGetDouble(d,DEAL_FEE);
      // une sortie de BUY est un deal SELL
      int side=(typ==DEAL_TYPE_SELL)?1:-1;
      if(k++>0) s+=",";
      s+="{\"kind\":\"trade\",\"tk\":"+IntegerToString((long)d)+
         ",\"sym\":"+Q(sym)+
         ",\"side\":"+IntegerToString(side)+
         ",\"vol\":"+D(HistoryDealGetDouble(d,DEAL_VOLUME))+
         ",\"in\":"+D(inPx,dg)+",\"tin\":"+IntegerToString(inT)+
         ",\"out\":"+D(HistoryDealGetDouble(d,DEAL_PRICE),dg)+
         ",\"time\":"+IntegerToString(HistoryDealGetInteger(d,DEAL_TIME))+
         ",\"profit\":"+D(pl)+
         ",\"magic\":"+IntegerToString(magic)+
         ",\"reason\":"+IntegerToString(HistoryDealGetInteger(d,DEAL_REASON))+
         ",\"cmt\":"+Q(HistoryDealGetString(d,DEAL_COMMENT))+"}";
   }
   return s+"]";
}

string Calendar()
{
   MqlCalendarValue v[];
   datetime day=iTime(InpSymbol,PERIOD_D1,0);
   string s="[";
   int n=CalendarValueHistory(v,day,day+86400,NULL,"USD");
   int k=0;
   for(int i=0;i<n;i++)
   {
      MqlCalendarEvent ev;
      if(!CalendarEventById(v[i].event_id,ev)) continue;
      if(ev.importance<CALENDAR_IMPORTANCE_MODERATE) continue;
      if(k++>0) s+=",";
      s+="{\"time\":"+IntegerToString((long)v[i].time)+
         ",\"name\":"+Q(ev.name)+
         ",\"imp\":"+IntegerToString((int)ev.importance)+
         ",\"done\":"+(v[i].HasActualValue()?"true":"false")+
         ",\"actual\":"+(v[i].HasActualValue()?D(v[i].GetActualValue(),2):"null")+
         ",\"forecast\":"+(v[i].HasForecastValue()?D(v[i].GetForecastValue(),2):"null")+"}";
      if(k>=12) break;
   }
   return s+"]";
}

void WriteState()
{
   int dg=(int)SymbolInfoInteger(InpSymbol,SYMBOL_DIGITS);
   string js="{\"v\":1,\"server\":"+IntegerToString((long)TimeCurrent())+
      ",\"gmt\":"+IntegerToString((long)TimeGMT())+
      ",\"sym\":"+Q(InpSymbol)+
      ",\"bid\":"+D(SymbolInfoDouble(InpSymbol,SYMBOL_BID),dg)+
      ",\"ask\":"+D(SymbolInfoDouble(InpSymbol,SYMBOL_ASK),dg)+
      ",\"acct\":"+Account()+
      ",\"lv\":"+Levels(dg)+
      ",\"candles\":"+Candles(dg)+
      ",\"pos\":"+Positions()+
      ",\"deals\":"+Deals()+
      ",\"cal\":"+Calendar()+"}";
   int f=FileOpen("SMCT\\state.tmp",FILE_WRITE|FILE_TXT|FILE_ANSI);
   if(f==INVALID_HANDLE){ Print("SMCT_Export : ecriture impossible, erreur ",GetLastError()); return; }
   FileWriteString(f,js);
   FileClose(f);
   FileMove("SMCT\\state.tmp",0,"SMCT\\state.json",FILE_REWRITE);
}
