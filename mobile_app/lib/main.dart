import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

const apiBase = String.fromEnvironment(
  'ROCCO_API',
  defaultValue: 'https://uko-icgh.onrender.com',
);

const Color navy = Color(0xFF070B16);
const Color panel = Color(0xFF101A2D);
const Color blue = Color(0xFF168BFF);
const Color ice = Color(0xFF8CCBFF);

void main() => runApp(const UkoApp());

class UkoApp extends StatelessWidget {
  const UkoApp({super.key});

  @override
  Widget build(BuildContext context) {
    final deviceLocale = WidgetsBinding.instance.platformDispatcher.locale;
    final language = ['ar', 'en'].contains(deviceLocale.languageCode)
        ? deviceLocale.languageCode
        : 'en';

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'UKO',
      locale: Locale(language),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: navy,
        colorScheme: const ColorScheme.dark(
          primary: blue,
          secondary: ice,
          surface: panel,
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: false,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF0C1424),
          hintStyle: const TextStyle(color: Colors.white54),
          labelStyle: const TextStyle(color: ice),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Colors.white12),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: blue, width: 1.5),
          ),
        ),
      ),
      home: const UkoHomePage(),
    );
  }
}

class Api {
  static Future<String?> token() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString('token');
  }

  static Future<Map<String, dynamic>> request(
    String path, {
    String method = 'GET',
    Map<String, dynamic>? body,
    bool auth = true,
  }) async {
    final savedToken = await token();
    final headers = <String, String>{
      'Content-Type': 'application/json',
      if (auth && savedToken != null) 'Authorization': 'Bearer $savedToken',
    };

    final uri = Uri.parse('$apiBase$path');
    late final http.Response response;

    if (method == 'POST') {
      response = await http
          .post(uri, headers: headers, body: jsonEncode(body ?? {}))
          .timeout(const Duration(seconds: 25));
    } else {
      response = await http
          .get(uri, headers: headers)
          .timeout(const Duration(seconds: 25));
    }

    final decoded = response.body.isEmpty
        ? <String, dynamic>{}
        : jsonDecode(response.body);

    final data = decoded is Map<String, dynamic>
        ? decoded
        : <String, dynamic>{};

    if (response.statusCode >= 400) {
      throw Exception(data['error'] ?? 'Request failed');
    }
    return data;
  }
}

class UkoHomePage extends StatefulWidget {
  const UkoHomePage({super.key});

  @override
  State<UkoHomePage> createState() => _UkoHomePageState();
}

class _UkoHomePageState extends State<UkoHomePage> {
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  final messageController = TextEditingController();

  bool busy = false;
  bool loggedIn = false;
  bool createAccount = false;
  int tab = 0;

  String assistantReply = '';
  String? selectedProject;
  List<dynamic> projects = [];

  bool get isArabic =>
      Localizations.localeOf(context).languageCode == 'ar';

  String tr(String ar, String en) => isArabic ? ar : en;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    messageController.dispose();
    super.dispose();
  }

  Future<void> _restoreSession() async {
    final savedToken = await Api.token();
    if (savedToken == null) return;

    await _perform(() async {
      await _loadProjects();
      if (mounted) setState(() => loggedIn = true);
    });
  }

  Future<void> _perform(Future<void> Function() action) async {
    if (mounted) setState(() => busy = true);
    try {
      await action();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFF8B2635),
        ),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _loadProjects() async {
    final response = await Api.request('/projects');
    final raw = response['projects'] ??
        response.values.firstWhere(
          (value) => value is List,
          orElse: () => <dynamic>[],
        );

    if (raw is List) {
      projects = List<dynamic>.from(raw);
    } else {
      projects = [];
    }

    if (selectedProject != null &&
        !projects.any((project) => project['id'] == selectedProject)) {
      selectedProject = null;
    }
  }

  Future<void> _authenticate() async {
    final email = emailController.text.trim();
    final password = passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showMessage(tr('أدخل البريد الإلكتروني وكلمة المرور.', 'Enter your email and password.'));
      return;
    }
    if (createAccount && password.length < 10) {
      _showMessage(tr(
        'كلمة المرور يجب أن تكون 10 أحرف على الأقل.',
        'Password must contain at least 10 characters.',
      ));
      return;
    }

    await _perform(() async {
      final endpoint = createAccount ? '/auth/register' : '/auth/login';
      final response = await Api.request(
        endpoint,
        method: 'POST',
        auth: false,
        body: {'email': email, 'password': password},
      );

      final newToken = response['token'];
      if (newToken is! String || newToken.isEmpty) {
        throw Exception('The server did not return a session token.');
      }

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('token', newToken);
      await _loadProjects();

      if (mounted) {
        setState(() {
          loggedIn = true;
          tab = 0;
        });
      }
    });
  }

  Future<void> _createProject() async {
    await _perform(() async {
      await Api.request(
        '/projects',
        method: 'POST',
        body: {
          'title': tr('مشروع جديد', 'New project'),
          'kind': 'creative',
        },
      );
      await _loadProjects();
      if (mounted) setState(() => tab = 1);
    });
  }

  Future<void> _sendMessage() async {
    final text = messageController.text.trim();
    if (text.isEmpty) return;

    await _perform(() async {
      final response = await Api.request(
        '/chat',
        method: 'POST',
        body: {'message': text, 'projectId': selectedProject},
      );

      final message = response['message'];
      final content = message is Map ? message['content'] : null;

      if (mounted) {
        setState(() {
          assistantReply = content?.toString() ??
              tr('وصلت الرسالة، لكن لم يرجع الخادم نصًا للرد.', 'The request was sent, but the server returned no reply text.');
        });
        messageController.clear();
        tab = 2;
      }
    });
  }

  Future<void> _signOut() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('token');
    if (!mounted) return;
    setState(() {
      loggedIn = false;
      projects = [];
      selectedProject = null;
      assistantReply = '';
      tab = 0;
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        body: busy
            ? const Center(
                child: CircularProgressIndicator(color: ice),
              )
            : loggedIn
                ? _buildMainArea()
                : _buildLogin(),
      ),
    );
  }

  Widget _buildLogin() {
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const SizedBox(height: 24),
                _LanternMark(size: 104),
                const SizedBox(height: 14),
                const Text(
                  'UKO',
                  style: TextStyle(
                    fontSize: 42,
                    letterSpacing: 8,
                    fontWeight: FontWeight.w300,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tr('اصنع، استكشف، وتجاوز الحدود', 'Create • Explore • Beyond'),
                  style: const TextStyle(color: ice, letterSpacing: 1),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 38),
                _glassPanel(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        createAccount
                            ? tr('إنشاء حساب جديد', 'Create your account')
                            : tr('مرحبًا بك في UKO', 'Welcome to UKO'),
                        style: const TextStyle(
                          fontSize: 23,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        tr('سجّل الدخول للمتابعة', 'Sign in to continue'),
                        style: const TextStyle(color: Colors.white60),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: emailController,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.mail_outline),
                          labelText: tr('البريد الإلكتروني', 'Email address'),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: passwordController,
                        obscureText: true,
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.lock_outline),
                          labelText: tr('كلمة المرور', 'Password'),
                          helperText: createAccount
                              ? tr('10 أحرف على الأقل', 'At least 10 characters')
                              : null,
                        ),
                      ),
                      const SizedBox(height: 22),
                      _primaryButton(
                        label: createAccount
                            ? tr('إنشاء الحساب', 'Create account')
                            : tr('تسجيل الدخول', 'Sign in'),
                        icon: Icons.arrow_forward_rounded,
                        onPressed: _authenticate,
                      ),
                      const SizedBox(height: 10),
                      TextButton(
                        onPressed: () {
                          setState(() => createAccount = !createAccount);
                        },
                        child: Text(
                          createAccount
                              ? tr('لديك حساب بالفعل؟ تسجيل الدخول', 'Already have an account? Sign in')
                              : tr('ليس لديك حساب؟ إنشاء حساب', 'New to UKO? Create an account'),
                          style: const TextStyle(color: ice),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),
                const Text(
                  'AR',
                  style: TextStyle(
                    color: ice,
                    fontSize: 20,
                    fontStyle: FontStyle.italic,
                    letterSpacing: 4,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMainArea() {
    final pages = [
      _buildDashboard(),
      _buildProjectsPage(),
      _buildChatPage(),
      _buildAccountPage(),
    ];

    return SafeArea(
      child: Column(
        children: [
          _buildTopBar(),
          Expanded(child: pages[tab]),
          NavigationBar(
            backgroundColor: const Color(0xFF0B1220),
            indicatorColor: blue.withOpacity(0.22),
            selectedIndex: tab,
            onDestinationSelected: (index) => setState(() => tab = index),
            destinations: [
              NavigationDestination(
                icon: const Icon(Icons.home_outlined),
                selectedIcon: const Icon(Icons.home, color: ice),
                label: tr('الرئيسية', 'Home'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.folder_outlined),
                selectedIcon: const Icon(Icons.folder, color: ice),
                label: tr('مشاريعي', 'Projects'),
              ),
              NavigationDestination(
                icon: const Icon(Icons.auto_awesome_outlined),
                selectedIcon: const Icon(Icons.auto_awesome, color: ice),
                label: 'ROCCO',
              ),
              NavigationDestination(
                icon: const Icon(Icons.account_circle_outlined),
                selectedIcon: const Icon(Icons.account_circle, color: ice),
                label: tr('حسابي', 'Account'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
      child: Row(
        children: [
          const _LanternMark(size: 34),
          const SizedBox(width: 10),
          const Text(
            'UKO',
            style: TextStyle(
              fontSize: 22,
              letterSpacing: 3,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          IconButton(
            tooltip: tr('تحديث المشاريع', 'Refresh projects'),
            onPressed: () => _perform(_loadProjects),
            icon: const Icon(Icons.refresh, color: ice),
          ),
        ],
      ),
    );
  }

  Widget _buildDashboard() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
      children: [
        Container(
          height: 178,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            gradient: const LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF123D75), Color(0xFF10182B), Color(0xFF080D19)],
            ),
            border: Border.all(color: blue.withOpacity(0.65)),
            boxShadow: [
              BoxShadow(
                color: blue.withOpacity(0.12),
                blurRadius: 24,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Stack(
            children: [
              const Positioned(
                right: -8,
                bottom: -24,
                child: Icon(
                  Icons.auto_awesome,
                  size: 150,
                  color: Color(0x223E9FFF),
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    tr('أفكارك تبدأ من هنا', 'Your ideas start here'),
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    tr('مع UKO، افتح مساحة جديدة للإبداع.', 'Make room for new possibilities with UKO.'),
                    style: const TextStyle(color: Colors.white70),
                  ),
                  const SizedBox(height: 16),
                  TextButton.icon(
                    onPressed: () => setState(() => tab = 2),
                    icon: const Icon(Icons.arrow_forward, color: ice),
                    label: Text(
                      tr('ابدأ مع ROCCO', 'Start with ROCCO'),
                      style: const TextStyle(color: ice),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Text(
          tr('مساحة عملك', 'Your workspace'),
          style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _featureCard(
                icon: Icons.folder_copy_outlined,
                title: tr('مشاريعي', 'My projects'),
                subtitle: '${projects.length} ${tr('مشروع', 'projects')}',
                onTap: () => setState(() => tab = 1),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _featureCard(
                icon: Icons.auto_awesome,
                title: 'ROCCO',
                subtitle: tr('المساعد الذكي', 'AI assistant'),
                onTap: () => setState(() => tab = 2),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _featureCard(
          icon: Icons.add_circle_outline,
          title: tr('إنشاء مشروع', 'Create a project'),
          subtitle: tr('ابدأ مساحة عمل جديدة', 'Start a new workspace'),
          onTap: _createProject,
          horizontal: true,
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Text(
                tr('أحدث المشاريع', 'Recent projects'),
                style: const TextStyle(fontSize: 19, fontWeight: FontWeight.bold),
              ),
            ),
            TextButton(
              onPressed: () => setState(() => tab = 1),
              child: Text(tr('عرض الكل', 'View all')),
            ),
          ],
        ),
        if (projects.isEmpty)
          _emptyState(
            icon: Icons.folder_open_outlined,
            title: tr('لا توجد مشاريع بعد', 'No projects yet'),
            subtitle: tr('أنشئ مشروعك الأول للبدء.', 'Create your first project to get started.'),
          )
        else
          ...projects.take(3).map(_projectTile),
      ],
    );
  }

  Widget _buildProjectsPage() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr('مشاريعي', 'My projects'),
                style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
              ),
            ),
            IconButton.filled(
              onPressed: _createProject,
              icon: const Icon(Icons.add),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (projects.isEmpty)
          _emptyState(
            icon: Icons.folder_open_outlined,
            title: tr('مساحتك تبدأ بمشروع', 'Your workspace starts with a project'),
            subtitle: tr('لم تتم إضافة أي مشاريع بعد.', 'You have not added any projects yet.'),
          )
        else
          ...projects.map(_projectTile),
      ],
    );
  }

  Widget _projectTile(dynamic project) {
    final title = project is Map
        ? (project['title']?.toString() ?? tr('مشروع بدون اسم', 'Untitled project'))
        : tr('مشروع', 'Project');
    final id = project is Map ? project['id']?.toString() : null;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: ListTile(
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: blue.withOpacity(0.14),
            borderRadius: BorderRadius.circular(13),
          ),
          child: const Icon(Icons.folder_outlined, color: ice),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(tr('مساحة عمل', 'Workspace')),
        trailing: const Icon(Icons.chevron_right, color: ice),
        onTap: () {
          setState(() {
            selectedProject = id;
            tab = 2;
          });
        },
      ),
    );
  }

  Widget _buildChatPage() {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: blue.withOpacity(0.18),
                  border: Border.all(color: blue),
                ),
                child: const Icon(Icons.auto_awesome, color: ice),
              ),
              const SizedBox(width: 12),
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ROCCO', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  Text('AI Assistant', style: TextStyle(color: ice, fontSize: 12)),
                ],
              ),
              const Spacer(),
              const Icon(Icons.circle, color: Colors.greenAccent, size: 9),
              const SizedBox(width: 5),
              Text(tr('المساعد', 'Assistant'), style: const TextStyle(color: Colors.white60, fontSize: 12)),
            ],
          ),
        ),
        const Divider(color: Colors.white12, height: 1),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(18),
            children: [
              _chatBubble(
                tr(
                  'مرحبًا! أنا ROCCO. كيف يمكنني مساعدتك اليوم؟',
                  'Hello! I am ROCCO. How can I help you today?',
                ),
                fromAssistant: true,
              ),
              if (assistantReply.isNotEmpty) ...[
                const SizedBox(height: 14),
                _chatBubble(assistantReply, fromAssistant: true),
              ],
              if (assistantReply.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 24),
                  child: Text(
                    tr('اكتب رسالتك بالأسفل لبدء المحادثة.', 'Write a message below to start the conversation.'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white38),
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 8, 14, 14),
          child: Column(
            children: [
              DropdownButtonFormField<String>(
                value: selectedProject,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: tr('ربط المحادثة بمشروع (اختياري)', 'Attach to a project (optional)'),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                items: [
                  DropdownMenuItem<String>(
                    value: null,
                    child: Text(tr('محادثة عامة', 'General chat')),
                  ),
                  ...projects.map((project) {
                    final id = project['id']?.toString();
                    return DropdownMenuItem<String>(
                      value: id,
                      child: Text(project['title']?.toString() ?? tr('مشروع', 'Project')),
                    );
                  }),
                ],
                onChanged: (value) => setState(() => selectedProject = value),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: messageController,
                      minLines: 1,
                      maxLines: 4,
                      onSubmitted: (_) => _sendMessage(),
                      decoration: InputDecoration(
                        hintText: tr('اكتب رسالتك هنا...', 'Write your message...'),
                        prefixIcon: const Icon(Icons.auto_awesome, color: ice),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sendMessage,
                    style: IconButton.styleFrom(
                      backgroundColor: blue,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(52, 52),
                    ),
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _chatBubble(String text, {required bool fromAssistant}) {
    return Align(
      alignment: fromAssistant ? AlignmentDirectional.centerStart : AlignmentDirectional.centerEnd,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 330),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: fromAssistant ? panel : const Color(0xFF123D75),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: fromAssistant ? Colors.white12 : blue.withOpacity(0.7)),
        ),
        child: Text(text, style: const TextStyle(height: 1.5)),
      ),
    );
  }

  Widget _buildAccountPage() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Text(
          tr('الحساب', 'Account'),
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 18),
        _glassPanel(
          child: Row(
            children: [
              const _LanternMark(size: 52),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('UKO Account', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
                    Text(emailController.text.trim(), style: const TextStyle(color: Colors.white60)),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        _accountRow(Icons.language, tr('اللغة', 'Language'), tr('تُحدّد حسب لغة الجهاز حاليًا', 'Currently follows your device language')),
        _accountRow(Icons.security_outlined, tr('الأمان والخصوصية', 'Security & privacy'), tr('إعدادات الأمان المتقدمة قيد التطوير', 'Advanced security settings are planned')),
        _accountRow(Icons.sync, tr('المزامنة بين الأجهزة', 'Device sync'), tr('ستُضاف بعد تجهيز خدمة الحسابات', 'Will be added with account services')),
        const SizedBox(height: 20),
        OutlinedButton.icon(
          onPressed: _signOut,
          icon: const Icon(Icons.logout),
          label: Text(tr('تسجيل الخروج', 'Sign out')),
          style: OutlinedButton.styleFrom(
            foregroundColor: ice,
            side: const BorderSide(color: blue),
            padding: const EdgeInsets.symmetric(vertical: 14),
          ),
        ),
      ],
    );
  }

  Widget _accountRow(IconData icon, String title, String subtitle) {
    return Container(
      margin: const EdgeInsets.only(bottom: 9),
      decoration: BoxDecoration(
        color: panel,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: ListTile(
        leading: Icon(icon, color: ice),
        title: Text(title),
        subtitle: Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
      ),
    );
  }

  Widget _featureCard({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool horizontal = false,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: blue.withOpacity(0.38)),
        ),
        child: horizontal
            ? Row(
                children: [
                  Icon(icon, color: ice, size: 30),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                      ],
                    ),
                  ),
                  const Icon(Icons.arrow_forward_ios, color: ice, size: 15),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, color: ice, size: 30),
                  const SizedBox(height: 16),
                  Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(subtitle, style: const TextStyle(color: Colors.white54, fontSize: 12)),
                ],
              ),
      ),
    );
  }

  Widget _emptyState({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: panel.withOpacity(0.7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white10),
      ),
      child: Column(
        children: [
          Icon(icon, color: ice, size: 42),
          const SizedBox(height: 10),
          Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 5),
          Text(subtitle, style: const TextStyle(color: Colors.white54), textAlign: TextAlign.center),
        ],
      ),
    );
  }

  Widget _glassPanel({required Widget child}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: panel.withOpacity(0.88),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: blue.withOpacity(0.45)),
        boxShadow: [
          BoxShadow(
            color: blue.withOpacity(0.08),
            blurRadius: 24,
            spreadRadius: 1,
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _primaryButton({
    required String label,
    required IconData icon,
    required VoidCallback onPressed,
  }) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        gradient: const LinearGradient(
          colors: [Color(0xFF168BFF), Color(0xFF0753B8)],
        ),
        boxShadow: [
          BoxShadow(color: blue.withOpacity(0.25), blurRadius: 16),
        ],
      ),
      child: FilledButton.icon(
        onPressed: onPressed,
        icon: Icon(icon),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.bold)),
        style: FilledButton.styleFrom(
          backgroundColor: Colors.transparent,
          shadowColor: Colors.transparent,
          padding: const EdgeInsets.symmetric(vertical: 16),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
      ),
    );
  }
}

class _LanternMark extends StatelessWidget {
  final double size;

  const _LanternMark({required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [
            blue.withOpacity(0.30),
            const Color(0xFF0B1424),
            navy,
          ],
        ),
        border: Border.all(color: blue.withOpacity(0.65)),
        boxShadow: [
          BoxShadow(color: blue.withOpacity(0.22), blurRadius: size * 0.35),
        ],
      ),
      child: Icon(
        Icons.lightbulb_outline_rounded,
        size: size * 0.58,
        color: ice,
      ),
    );
  }
}
