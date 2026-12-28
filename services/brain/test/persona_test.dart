import 'package:jarvis_brain/jarvis_brain.dart';
import 'package:test/test.dart';

void main() {
  test('sin perfil usa solo la personalidad', () {
    expect(buildSystemPrompt(), jarvisPersona);
    expect(buildSystemPrompt(profile: '   \n'), jarvisPersona);
  });

  test('agrega el perfil al final de la personalidad', () {
    final prompt = buildSystemPrompt(
      persona: 'Eres Jarvis.',
      profile: 'Me llamo Damián.\n',
    );

    expect(prompt, startsWith('Eres Jarvis.\n\n'));
    expect(prompt, endsWith('Me llamo Damián.\n'));
  });

  test('recorta un perfil demasiado largo', () {
    final prompt = buildSystemPrompt(persona: 'P', profile: 'a' * 10000);

    expect(prompt.length, lessThan(maxProfileLength + 200));
  });
}
