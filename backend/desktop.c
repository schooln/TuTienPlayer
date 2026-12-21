#include <stdio.h>
extern int start_server(const char*);
extern void stop_server(void);
static int running;
#ifdef _WIN32
#include <windows.h>
static HWND entry, status, button;
static LRESULT CALLBACK handler(HWND win,UINT msg,WPARAM wp,LPARAM lp){
    if(msg==WM_DESTROY){PostQuitMessage(0);return 0;}
    if(msg==WM_COMMAND && (HWND)lp==button && HIWORD(wp)==BN_CLICKED){
        char addr[96],txt[140];
        GetWindowTextA(entry,addr,sizeof addr);
        if(running){stop_server();running=0;SetWindowTextW(status,L"Đã dừng");}
        else{
            int error=start_server(addr);
            if(error){SetWindowTextW(status,error==1?L"Nhập IP mạng nhà và cổng hợp lệ.":L"Không thể mở cổng. Kiểm tra IP và cổng.");return 0;}
            running=1;
            snprintf(txt,sizeof txt,"API TV    http://%s",addr);
            SetWindowTextA(status,txt);
        }
        EnableWindow(entry,!running);
        SetWindowTextW(button,running?L"Dừng máy chủ":L"Bật máy chủ");
        return 0;
    }
    return DefWindowProcW(win,msg,wp,lp);
}
static HWND control(HWND win,LPCWSTR kind,LPCWSTR label,int y,int height,DWORD style){
    HWND w=CreateWindowW(kind,label,WS_VISIBLE|WS_CHILD|style,24,y,404,height,win,NULL,GetModuleHandleW(NULL),NULL);
    SendMessageW(w,WM_SETFONT,(WPARAM)GetStockObject(DEFAULT_GUI_FONT),TRUE);
    return w;
}
void launch(const char* ip){
    SetProcessDPIAware();
    WNDCLASSW cls={0};
    cls.lpfnWndProc=handler;
    cls.hInstance=GetModuleHandleW(NULL);
    cls.hCursor=LoadCursor(NULL,IDC_ARROW);
    cls.hbrBackground=(HBRUSH)(COLOR_BTNFACE+1);
    cls.lpszClassName=L"TuTienServer";
    RegisterClassW(&cls);
    HWND win=CreateWindowW(cls.lpszClassName,L"Tu Tiên   •   Máy chủ TV",WS_CAPTION|WS_SYSMENU|WS_MINIMIZEBOX,CW_USEDEFAULT,CW_USEDEFAULT,470,294,NULL,NULL,cls.hInstance,NULL);
    if(!win)return;
    control(win,L"STATIC",L"Địa chỉ máy tính trong mạng nhà  (IP:cổng)",20,22,0);
    entry=control(win,L"EDIT",L"",48,28,WS_TABSTOP|WS_BORDER|ES_AUTOHSCROLL);
    SetWindowTextA(entry,ip);
    button=control(win,L"BUTTON",L"Bật máy chủ",92,40,WS_TABSTOP|BS_DEFPUSHBUTTON);
    status=control(win,L"STATIC",L"Đã dừng",150,28,0);
    control(win,L"STATIC",L"Nhập địa chỉ API vào Cài đặt trên TV. Đóng cửa sổ để dừng.",193,38,0);
    ShowWindow(win,SW_SHOW);
    MSG msg;
    while(GetMessageW(&msg,NULL,0,0)>0){
        if(!IsDialogMessageW(win,&msg)){TranslateMessage(&msg);DispatchMessageW(&msg);}
    }
}
#else
#include <gtk/gtk.h>
static GtkWidget *entry,*status;
static void toggle(GtkButton *button,gpointer unused){
    (void)unused;
    if(running){stop_server();running=0;gtk_label_set_text(GTK_LABEL(status),"Đã dừng");}
    else{
        const char *addr=gtk_entry_get_text(GTK_ENTRY(entry));
        int error=start_server(addr);
        if(error){gtk_label_set_text(GTK_LABEL(status),error==1?"Nhập IP mạng nhà và cổng hợp lệ.":"Không thể mở cổng. Kiểm tra IP và cổng.");return;}
        running=1;
        char text[140];
        snprintf(text,sizeof text,"API TV    http://%s",addr);
        gtk_label_set_text(GTK_LABEL(status),text);
    }
    gtk_widget_set_sensitive(entry,!running);
    gtk_button_set_label(button,running?"Dừng máy chủ":"Bật máy chủ");
}
void launch(const char* ip){
    gtk_init(NULL,NULL);
    GtkWidget *win=gtk_window_new(GTK_WINDOW_TOPLEVEL);
    gtk_window_set_title(GTK_WINDOW(win),"Tu Tiên   •   Máy chủ TV");
    gtk_container_set_border_width(GTK_CONTAINER(win),26);
    GtkWidget *box=gtk_box_new(GTK_ORIENTATION_VERTICAL,14);
    gtk_container_add(GTK_CONTAINER(win),box);
    gtk_container_add(GTK_CONTAINER(box),gtk_label_new("Địa chỉ máy tính trong mạng nhà  (IP:cổng)"));
    entry=gtk_entry_new();
    gtk_entry_set_text(GTK_ENTRY(entry),ip);
    gtk_container_add(GTK_CONTAINER(box),entry);
    GtkWidget *btn=gtk_button_new_with_label("Bật máy chủ");
    gtk_style_context_add_class(gtk_widget_get_style_context(btn),"suggested-action");
    gtk_container_add(GTK_CONTAINER(box),btn);
    status=gtk_label_new("Đã dừng");
    gtk_label_set_selectable(GTK_LABEL(status),TRUE);
    gtk_container_add(GTK_CONTAINER(box),status);
    gtk_container_add(GTK_CONTAINER(box),gtk_label_new("Nhập địa chỉ API vào Cài đặt trên TV. Đóng cửa sổ để dừng."));
    g_signal_connect(btn,"clicked",G_CALLBACK(toggle),NULL);
    g_signal_connect(win,"destroy",G_CALLBACK(gtk_main_quit),NULL);
    gtk_widget_show_all(win);
    gtk_widget_grab_focus(btn);
    gtk_main();
}
#endif
