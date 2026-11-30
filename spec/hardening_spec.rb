# frozen_string_literal: true
require 'spec_helper'
require 'timeout'

module JMESPath
  describe '.search' do
    context 'comparing values' do
      # Each `[@,@]` doubles the number of leaves of the value, so 40 of them
      # build a value that is far too large to walk leaf by leaf.
      let(:huge) { (['[@,@]'] * 40).join(' | ') }

      it 'compares a huge value with itself' do
        Timeout.timeout(10) do
          expect(JMESPath.search("#{huge} | @ == @", 1)).to be(true)
          expect(JMESPath.search("#{huge} | @ != @", 1)).to be(false)
        end
      end

      it 'compares two huge values' do
        Timeout.timeout(10) do
          expect(JMESPath.search("(#{huge}) == (#{huge})", 1)).to be(true)
          expect(JMESPath.search("(#{huge}) != (#{huge})", 1)).to be(false)
          expect(JMESPath.search("contains([#{huge}], #{huge})", 1)).to be(true)
          expect(JMESPath.search("[{x: #{huge}, y: #{huge}}][?x == y]", 1).size).to eq(1)
        end
      end

      it 'compares two huge values that differ' do
        other = (['[@,@]'] * 40).join(' | ').sub('[@,@]', '[@,`2`]')
        Timeout.timeout(10) do
          expect(JMESPath.search("(#{huge}) == (#{other})", 1)).to be(false)
          expect(JMESPath.search("(#{other}) == (#{other})", 1)).to be(true)
        end
      end

      it 'compares arrays by their contents' do
        data = { 'a' => [1, ['x']], 'same' => [1, ['x']], 'other' => [1, ['y']], 'longer' => [1, ['x'], 2] }
        expect(JMESPath.search('a == same', data)).to be(true)
        expect(JMESPath.search('a == other', data)).to be(false)
        expect(JMESPath.search('a == longer', data)).to be(false)
      end

      it 'compares hashes by their contents' do
        data = {
          'a' => { 'x' => nil }, 'same' => { 'x' => nil },
          'other_key' => { 'y' => nil }, 'bigger' => { 'x' => nil, 'y' => 1 }
        }
        expect(JMESPath.search('a == same', data)).to be(true)
        expect(JMESPath.search('a == other_key', data)).to be(false)
        expect(JMESPath.search('a == bigger', data)).to be(false)
      end

      it 'compares hashes that compare their keys by identity' do
        by_identity = {}.compare_by_identity
        by_identity['x'.dup] = 1
        data = { 'a' => { 'x' => 1 }, 'b' => by_identity }
        expect(JMESPath.search('a == b', data)).to be(true)
        expect(JMESPath.search('b == a', data)).to be(true)
      end

      it 'compares hash subclasses by the keys they store' do
        ignores_case = Class.new(Hash) do
          def key?(key)
            super(key.downcase)
          end

          def [](key)
            super(key.downcase)
          end
        end
        headers = ignores_case.new
        headers['type'] = 1
        data = { 'a' => { 'TYPE' => 1 }, 'b' => headers }
        expect(JMESPath.search('a == b', data)).to be(false)
        expect(JMESPath.search('b == a', data)).to be(false)
      end

      it 'does not treat values of different types as equal' do
        data = { 'ary' => [], 'hash' => {}, 'str' => '', 'num' => 0 }
        expect(JMESPath.search('ary == hash', data)).to be(false)
        expect(JMESPath.search('ary == str', data)).to be(false)
        expect(JMESPath.search('num == str', data)).to be(false)
      end
    end

    context 'long expressions' do
      it 'evaluates a long chain of pipes' do
        expression = (['a'] * 50_000).join(' | ')
        Timeout.timeout(30) do
          expect(JMESPath.search(expression, 'a' => 1)).to be_nil
        end
      end

      it 'evaluates a long chain of fields' do
        data = {}
        data['a'] = data
        expression = (['a'] * 50_000).join('.')
        Timeout.timeout(30) do
          expect(JMESPath.search(expression, data)).to be(data)
        end
      end

      it 'evaluates fields mixed with other expressions' do
        data = { 'a' => { 'b' => [{ 'c' => { 'd' => 1 } }, { 'c' => { 'd' => 2 } }] } }
        expect(JMESPath.search('a.b[*].c.d', data)).to eq([1, 2])
        expect(JMESPath.search('a.b[1].c.d', data)).to eq(2)
      end
    end

    context 'nested expressions' do
      it 'raises a syntax error when nested too deeply' do
        too_deep = ['(' * 10_000 + 'a', '!' * 10_000 + 'a', '[' * 10_000 + 'a']
        too_deep.each do |expression|
          expect { JMESPath.search(expression, {}) }.to raise_error(Errors::SyntaxError)
        end
      end

      it 'accepts nesting up to the limit' do
        depth = Parser::MAX_DEPTH - 1
        expression = '(' * depth + 'a' + ')' * depth
        expect(JMESPath.search(expression, 'a' => 1)).to eq(1)
      end

      it 'does not count long chains of && toward the limit' do
        expression = (['a'] * 300).join(' && ')
        expect(JMESPath.search(expression, 'a' => 1)).to eq(1)
      end
    end

    context 'contains' do
      it 'returns false for a string and a value that is not a string' do
        expect(JMESPath.search('contains(`"abc"`, `1`)', {})).to be(false)
      end
    end

    context 'merge' do
      it 'raises an invalid type error for arguments that are not objects' do
        expect { JMESPath.search('merge(`1`)', {}) }.to raise_error(Errors::InvalidTypeError)
      end

      it 'returns nil for arguments that are not objects when errors are disabled' do
        expect(JMESPath.search('merge(`1`)', {}, disable_visit_errors: true)).to be_nil
      end
    end

    context 'invalid arguments' do
      # `1e999` is too large for a float and is parsed as infinity
      invalid = [
        'ceil(`1e999`)',
        'floor(`1e999`)',
        'to_string(`1e999`)'
      ]

      invalid.each do |expression|
        it "raises a JMESPath error for #{expression}" do
          expect { JMESPath.search(expression, [1, 2]) }.to raise_error(Errors::Error)
        end

        it "returns nil for #{expression} when errors are disabled" do
          expect(JMESPath.search(expression, [1, 2], disable_visit_errors: true)).to be_nil
        end
      end
    end

    context 'invalid expressions' do
      it 'raises a syntax error for a literal after a projection' do
        expect { JMESPath.search('[*]`1`', [1]) }.to raise_error(Errors::SyntaxError)
      end

      it 'raises a syntax error for an invalid byte sequence' do
        # 0xFF is never valid in UTF-8
        expression = "\"\xFF\"".dup.force_encoding('UTF-8')
        expect { JMESPath.search(expression, {}) }.to raise_error(Errors::SyntaxError)
      end
    end

    context 'large indexes' do
      it 'returns nil for an index that is too large' do
        expect(JMESPath.search('[99999999999999999999]', [1])).to be_nil
        expect(JMESPath.search('a[99999999999999999999].b', 'a' => [1])).to be_nil
      end

      it 'returns the elements that exist for a slice that is too large' do
        expect(JMESPath.search('[1:99999999999999999999]', [1, 2, 3])).to eq([2, 3])
      end
    end

    context 'structs' do
      let(:data) { Struct.new(:a).new(Struct.new(:b).new(1)) }

      it 'returns members' do
        expect(JMESPath.search('a.b', data)).to eq(1)
      end

      it 'returns nil for methods that are not members' do
        expect(JMESPath.search('to_s', data)).to be_nil
        expect(JMESPath.search('a.to_s', data)).to be_nil
      end

      it 'returns nil for an index' do
        expect(JMESPath.search('[0]', data)).to be_nil
      end
    end

    context 'literals' do
      it 'returns frozen values' do
        result = JMESPath.search('`{"a": ["b"]}`', {})
        expect(result).to be_frozen
        expect(result['a']).to be_frozen
        expect(result['a'][0]).to be_frozen
      end

      it 'returns the same value from a cached expression every time' do
        runtime = Runtime.new
        first = runtime.search('not_null(tags, `[]`)', {})
        expect { first << 'x' }.to raise_error(::RuntimeError)
        expect(runtime.search('not_null(tags, `[]`)', {})).to eq([])
      end
    end
  end
end
