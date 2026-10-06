import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/squad_model.dart';
import '../../services/squad_service.dart';
import '../../widgets/upi_pay_warning.dart';
import '../../theme/glass_theme.dart';

/// Split the trip's cost and settle up.
///
/// Anyone in the squad records what someone paid; every expense splits
/// equally across the squad; and the screen works out the fewest
/// payments that square everyone. "Pay" opens the phone's UPI app with
/// the amount filled in - the money moves person to person, and
/// Batasari never holds it.
class SquadExpensesScreen extends StatefulWidget {
  const SquadExpensesScreen({super.key, required this.squad});

  final Squad squad;

  @override
  State<SquadExpensesScreen> createState() => _SquadExpensesScreenState();
}

class _SquadExpensesScreenState extends State<SquadExpensesScreen> {
  List<SquadMember> _members = const [];
  List<SquadExpense> _expenses = const [];
  String? _myUpi;
  bool _loading = true;

  String? get _me => SquadService.myUserId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final results = await Future.wait([
      SquadService.members(widget.squad.id),
      SquadService.expenses(widget.squad.id),
      SquadService.myUpiId(),
    ]);

    if (!mounted) return;

    setState(() {
      _members = results[0] as List<SquadMember>;
      _expenses = results[1] as List<SquadExpense>;
      _myUpi = results[2] as String?;
      _loading = false;
    });
  }

  SquadMember? _member(String id) {
    for (final m in _members) {
      if (m.userId == id) return m;
    }

    return null;
  }

  String _name(String id) {
    if (id == _me) return "You";

    return _member(id)?.displayName ?? "A former member";
  }

  String _money(double amount) {
    final whole = amount.truncateToDouble() == amount;

    return "₹${whole ? amount.toStringAsFixed(0) : amount.toStringAsFixed(2)}";
  }

  void _snack(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _addExpense() async {
    if (_members.isEmpty || _me == null) return;

    final added = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _AddExpenseSheet(
        squadId: widget.squad.id,
        members: _members,
        me: _me!,
      ),
    );

    if (added == true) _load();
  }

  Future<void> _deleteExpense(SquadExpense e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text("Delete expense?"),
        content: Text("${e.description} · ${_money(e.amount)}"),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text("Cancel"),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text("Delete"),
          ),
        ],
      ),
    );

    if (ok != true) return;

    try {
      await SquadService.deleteExpense(e.id);
      _load();
    } catch (_) {
      _snack("Could not delete that expense.");
    }
  }

  Future<void> _editMyUpi() async {
    final controller = TextEditingController(text: _myUpi ?? "");
    String? error;

    final saved = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text("Your UPI ID"),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                "So your squad can pay you back in one tap. Only people "
                "in your squads can see it.",
                style: TextStyle(fontSize: 13, color: context.glass.ink2),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                autofocus: true,
                keyboardType: TextInputType.emailAddress,
                decoration: InputDecoration(
                  hintText: "yourname@okaxis",
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text("Cancel"),
            ),
            ElevatedButton(
              onPressed: () {
                final value = controller.text.trim();

                if (value.isNotEmpty &&
                    !SquadService.upiPattern.hasMatch(value)) {
                  setDialogState(
                    () => error = "That doesn't look like a UPI ID",
                  );
                  return;
                }

                Navigator.pop(dialogContext, value);
              },
              child: const Text("Save"),
            ),
          ],
        ),
      ),
    );

    controller.dispose();

    if (saved == null) return;

    try {
      await SquadService.setMyUpiId(saved);
      _load();
      _snack(saved.isEmpty ? "UPI ID removed" : "UPI ID saved");
    } catch (_) {
      _snack("Could not save your UPI ID.");
    }
  }

  Future<void> _pay(Settlement s) async {
    final payee = _member(s.toUserId);
    final upi = payee?.upiId;

    if (payee == null || upi == null || upi.isEmpty) {
      _snack(
        "${_name(s.toUserId)} hasn't added a UPI ID yet. Ask them to add "
        "it from Split costs.",
      );
      return;
    }

    final go = await confirmUpiPayment(
      context,
      payeeName: payee.displayName,
      amount: s.amount,
    );

    if (!go || !mounted) return;

    final opened = await SquadService.payByUpi(
      upiId: upi,
      payeeName: payee.displayName,
      amount: s.amount,
      note: "Batasari: ${widget.squad.name}",
    );

    // No UPI app - a desktop browser, or a phone without one. The UPI
    // ID on the clipboard still lets them pay from wherever they bank.
    if (!opened) {
      await Clipboard.setData(ClipboardData(text: upi));
      _snack(
        "No UPI app found. Copied $upi - pay ${_money(s.amount)} from your bank app.",
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = _expenses.fold<double>(0, (sum, e) => sum + e.amount);
    final perHead = _members.isEmpty ? 0.0 : total / _members.length;
    final settlements = SquadService.settlements(
      members: _members,
      expenses: _expenses,
    );

    return Scaffold(
      appBar: AppBar(title: const Text("Split costs")),
      floatingActionButton: _loading
          ? null
          : FloatingActionButton.extended(
              onPressed: _addExpense,
              icon: const Icon(Icons.add),
              label: const Text("Add expense"),
            ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                children: [
                  _summary(total, perHead),

                  if (_myUpi == null || _myUpi!.isEmpty) ...[
                    const SizedBox(height: 12),
                    _upiNudge(),
                  ],

                  const SizedBox(height: 18),
                  _heading("Settle up"),
                  const SizedBox(height: 8),

                  if (_expenses.isEmpty)
                    _note(
                      "Add what each person paid and this works out who owes whom.",
                    )
                  else if (settlements.isEmpty)
                    _note("All square. Nobody owes anybody.")
                  else
                    for (final s in settlements) _settlementTile(s),

                  const SizedBox(height: 18),
                  _heading("Expenses (${_expenses.length})"),
                  const SizedBox(height: 8),

                  if (_expenses.isEmpty)
                    _note(
                      "Nothing recorded yet. Tap Add expense after someone pays for tickets, food or a room.",
                    )
                  else
                    for (final e in _expenses) _expenseTile(e),

                  if (_myUpi != null && _myUpi!.isNotEmpty) ...[
                    const SizedBox(height: 18),
                    Center(
                      child: TextButton.icon(
                        onPressed: _editMyUpi,
                        icon: const Icon(Icons.edit, size: 16),
                        label: Text("Your UPI ID: $_myUpi"),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  Widget _summary(double total, double perHead) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: context.glass.brand,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(child: _stat("Trip total", _money(total))),
          Container(width: 1, height: 36, color: Colors.white24),
          Expanded(
            child: _stat(
              "Per person",
              _money(double.parse(perHead.toStringAsFixed(2))),
            ),
          ),
          Container(width: 1, height: 36, color: Colors.white24),
          Expanded(child: _stat("People", "${_members.length}")),
        ],
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Column(
      children: [
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(color: Colors.white70, fontSize: 11.5),
        ),
      ],
    );
  }

  Widget _upiNudge() {
    return InkWell(
      onTap: _editMyUpi,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: context.glass.orangeWash,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: context.glass.orange.withValues(alpha: 0.32),
          ),
        ),
        child: Row(
          children: [
            Icon(
              Icons.account_balance_wallet_outlined,
              color: context.glass.gold,
            ),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                "Add your UPI ID so your squad can pay you back in one tap.",
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
            ),
            Icon(Icons.chevron_right),
          ],
        ),
      ),
    );
  }

  Widget _heading(String text) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: context.glass.ink,
      ),
    );
  }

  Widget _note(String text) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.glass.line),
      ),
      child: Text(
        text,
        style: TextStyle(color: context.glass.ink2, fontSize: 13, height: 1.45),
      ),
    );
  }

  Widget _settlementTile(Settlement s) {
    final iPay = s.fromUserId == _me;
    final iGet = s.toUserId == _me;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
      decoration: BoxDecoration(
        color: iPay
            ? context.glass.dangerWash
            : iGet
            ? context.glass.successWash
            : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.glass.line),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: _name(s.fromUserId),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  TextSpan(text: iPay ? " owe " : " owes "),
                  TextSpan(
                    text: _name(s.toUserId),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const TextSpan(text: "  "),
                  TextSpan(
                    text: _money(s.amount),
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: context.glass.ink,
                    ),
                  ),
                ],
              ),
              style: TextStyle(fontSize: 14, color: context.glass.ink),
            ),
          ),
          if (iPay)
            ElevatedButton(
              onPressed: () => _pay(s),
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                minimumSize: const Size(0, 36),
              ),
              child: const Text("Pay by UPI"),
            ),
        ],
      ),
    );
  }

  Widget _expenseTile(SquadExpense e) {
    final mine = e.createdBy == _me;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: context.glass.line),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: context.glass.chip,
          child: Icon(Icons.receipt_long, color: context.glass.brand, size: 20),
        ),
        title: Text(
          e.description,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text("Paid by ${_name(e.paidBy)}"),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _money(e.amount),
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: context.glass.ink,
              ),
            ),
            if (mine)
              IconButton(
                tooltip: "Delete",
                onPressed: () => _deleteExpense(e),
                icon: const Icon(Icons.delete_outline, size: 20),
              ),
          ],
        ),
      ),
    );
  }
}

class _AddExpenseSheet extends StatefulWidget {
  const _AddExpenseSheet({
    required this.squadId,
    required this.members,
    required this.me,
  });

  final String squadId;
  final List<SquadMember> members;
  final String me;

  @override
  State<_AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends State<_AddExpenseSheet> {
  final _description = TextEditingController();
  final _amount = TextEditingController();
  late String _paidBy = widget.me;
  bool _saving = false;
  String? _error;

  static const _suggestions = [
    "Bus tickets",
    "Room",
    "Food",
    "Fuel",
    "Entry fees",
  ];

  @override
  void dispose() {
    _description.dispose();
    _amount.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final description = _description.text.trim();
    final amount = double.tryParse(_amount.text.trim());

    if (description.isEmpty) {
      setState(() => _error = "What was it for?");
      return;
    }

    if (amount == null || amount <= 0) {
      setState(() => _error = "Enter an amount");
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await SquadService.addExpense(
        squadId: widget.squadId,
        paidBy: _paidBy,
        amount: amount,
        description: description,
      );

      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (!mounted) return;

      setState(() {
        _saving = false;
        _error = "Could not save. Check your connection.";
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text(
            "Add an expense",
            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 14),

          TextField(
            controller: _description,
            textCapitalization: TextCapitalization.sentences,
            maxLength: 120,
            decoration: const InputDecoration(labelText: "What for?"),
          ),

          Wrap(
            spacing: 8,
            children: [
              for (final s in _suggestions)
                ActionChip(
                  label: Text(s),
                  onPressed: () => setState(() => _description.text = s),
                ),
            ],
          ),

          const SizedBox(height: 10),

          TextField(
            controller: _amount,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            inputFormatters: [
              FilteringTextInputFormatter.allow(
                RegExp(r"^\d{0,7}(\.\d{0,2})?"),
              ),
            ],
            decoration: const InputDecoration(
              labelText: "Amount",
              prefixText: "₹ ",
            ),
          ),

          const SizedBox(height: 14),

          DropdownButtonFormField<String>(
            initialValue: _paidBy,
            decoration: const InputDecoration(labelText: "Paid by"),
            items: [
              for (final m in widget.members)
                DropdownMenuItem(
                  value: m.userId,
                  child: Text(m.userId == widget.me ? "You" : m.displayName),
                ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _paidBy = v);
            },
          ),

          const SizedBox(height: 6),

          Text(
            "Split equally between all ${widget.members.length} people in the squad.",
            style: TextStyle(fontSize: 12, color: context.glass.ink2),
          ),

          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(color: context.glass.danger)),
          ],

          const SizedBox(height: 16),

          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _saving ? null : _save,
              child: _saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text("Add expense"),
            ),
          ),
        ],
      ),
    );
  }
}
