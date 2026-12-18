# frozen_string_literal: true

require 'inspec/resources/sshd_config'

# ssh-baseline reads /etc/ssh/sshd_config only. Debian keeps settings in sshd_config.d/ drop-ins
# and relies on compiled-in defaults, so the file alone says little. This replaces sshd_config,
# for ssh-baseline too, with the settings sshd actually uses, as `sshd -T` prints them.
# It falls back to the file when sshd -T cannot run.
class SshdEffectiveConfig < ::Inspec::Resources::SshdConfig
  name 'sshd_config'

  private

  def read_content
    return @content if defined?(@content)

    result = inspec.command('sshd -T')
    @content = result.exit_status.zero? ? normalise(result.stdout) : read_file_content(@conf_path)
  end

  # Writes the few values sshd -T prints differently from how ssh-baseline expects them.
  def normalise(text)
    lines = text.lines.map do |line|
      # sshd -T prints seconds; ssh-baseline expects the unit, as in "30s".
      line.sub(/\Alogingracetime (\d+)$/, 'logingracetime \1s')
    end
    # Renamed KbdInteractiveAuthentication in OpenSSH 8.7; sshd -T prints only the new name.
    kbd = text[/^kbdinteractiveauthentication (\S+)$/, 1]
    lines << "challengeresponseauthentication #{kbd}\n" if kbd && text !~ /^challengeresponseauthentication /
    lines.join
  end
end
