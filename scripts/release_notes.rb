version = ARGV.shift
unless ARGV.empty? && version&.match?(/\A\d+\.\d+\.\d+\z/)
  abort '用法：ruby scripts/release_notes.rb <x.y.z>'
end

path = File.expand_path('../CHANGELOG.md', __dir__)
abort '找不到 CHANGELOG.md' unless File.file?(path)

lines = File.readlines(path, encoding: 'UTF-8', chomp: true)
heading = "## #{version}"
sections = lines.each_index.select { |index| lines[index] == heading }

abort "CHANGELOG.md 缺少版本章节：#{heading}" if sections.empty?
abort "CHANGELOG.md 版本章节重复：#{heading}" if sections.length > 1

notes = lines.drop(sections.first + 1).take_while { |line| !line.start_with?('## ') }.join("\n").strip
abort "CHANGELOG.md 版本章节没有更新说明：#{heading}" if notes.empty?

puts notes
