require 'spec_helper'

describe ActiveHash::Base, "associations" do

  before do
    class City < ActiveHash::Base
      include ActiveHash::Associations
    end

    class Author < ActiveHash::Base
      include ActiveHash::Associations
    end

    class SchoolStatus < ActiveHash::Base
    end
  end

  after do
    Object.send :remove_const, :City
    Object.send :remove_const, :Author
    Object.send :remove_const, :SchoolStatus
  end

  describe "#has_many" do

    context "with ActiveHash children" do
      context "with default options" do
        before do
          Author.field :city_id
          @included_author_1 = Author.create :city_id => 1
          @included_author_2 = Author.create :city_id => 1
          @excluded_author = Author.create :city_id => 2
        end

        it "find the correct records" do
          City.has_many :authors
          city = City.create :id => 1
          expect(city.authors).to eq([@included_author_1, @included_author_2])
        end

        it "uses the correct class name when passed" do
          City.has_many :writers, :class_name => "Author"
          city = City.create :id => 1
          expect(city.writers).to eq([@included_author_1, @included_author_2])
        end
      end

      context "with a primary_key option" do
        before do
          Author.field :city_id
          City.field :author_identifier
          @author_1 = Author.create :city_id => 1
          @author_2 = Author.create :city_id => 10
          @author_3 = Author.create :city_id => 10
          City.has_many :authors, :primary_key => :author_identifier
        end

        it "finds the correct records" do
          city = City.create :id => 1, :author_identifier => 10
          expect(city.authors).to eq([@author_2, @author_3])
        end
      end

      context "with a foreign_key option" do
        before do
          Author.field :city_id
          Author.field :city_identifier
          @author_1 = Author.create :city_id => 1, :city_identifier => 10
          @author_2 = Author.create :city_id => 10, :city_identifier => 10
          @author_3 = Author.create :city_id => 10, :city_identifier => 5
          City.has_many :authors, :foreign_key => :city_identifier
        end

        it "finds the correct records" do
          city = City.create :id => 10
          expect(city.authors).to eq([@author_1, @author_2])
        end
      end
    end


    context "with a :through option" do
      before do
        class Country < ActiveHash::Base
          include ActiveHash::Associations
        end
        City.field :country_id
        City.create :id => 1, :country_id => 1
        City.create :id => 2, :country_id => 1
        City.create :id => 3, :country_id => 2
        Country.has_many :cities
      end

      after do
        Object.send :remove_const, :Country
      end

      context "through a has_many on the join model" do
        context "with default options" do
          before do
            Author.field :city_id
            @author_1 = Author.create :city_id => 1
            @author_2 = Author.create :city_id => 2
            @author_3 = Author.create :city_id => 3
            City.has_many :authors
            Country.has_many :authors, :through => :cities
          end

          it "find the correct records" do
            country = Country.create :id => 1
            expect(country.authors).to eq([@author_1, @author_2])
          end

          it "should find the correct record ids" do
            country = Country.create :id => 1
            expect(country.author_ids).to eq([@author_1.id, @author_2.id])
          end
        end

        context "with a primary_key option" do
          before do
            Author.field :city_id
            City.field :author_identifier
            City.find(1).author_identifier = 10
            City.find(2).author_identifier = 20
            @author_1 = Author.create :city_id => 1
            @author_2 = Author.create :city_id => 10
            @author_3 = Author.create :city_id => 30
            City.has_many :authors, :primary_key => :author_identifier
            Country.has_many :authors, :through => :cities
          end

          it "finds the correct records" do
            country = Country.create :id => 1
            expect(country.authors).to eq([@author_2])
          end
        end

        context "with a foreign_key option" do
          before do
            Author.field :city_identifier
            @author_1 = Author.create :city_identifier => 1
            @author_2 = Author.create :city_identifier => 3
            City.has_many :authors, :foreign_key => :city_identifier
            Country.has_many :authors, :through => :cities
          end

          it "finds the correct records" do
            country = Country.create :id => 1
            expect(country.authors).to eq([@author_1])
          end
        end

        context "with a class_name option" do
          before do
            Author.field :city_id
            @author_1 = Author.create :city_id => 1
            @author_2 = Author.create :city_id => 3
            City.has_many :writers, :class_name => "Author"
            Country.has_many :writers, :through => :cities
          end

          it "finds the correct records" do
            country = Country.create :id => 1
            expect(country.writers).to eq([@author_1])
          end
        end
      end

      context "through a belongs_to on the join model" do
        before do
          Author.field :city_id
          Author.belongs_to :school_status
          @school_status_1 = SchoolStatus.create :id => 1
          @school_status_2 = SchoolStatus.create :id => 2
          Author.create :city_id => 1, :school_status_id => 1
          Author.create :city_id => 1, :school_status_id => 1
          Author.create :city_id => 2, :school_status_id => 2
          City.has_many :authors
          City.has_many :school_statuses, :through => :authors
        end

        it "finds the correct records" do
          expect(City.find(1).school_statuses).to eq([@school_status_1])
        end
      end

      context "with a source option" do
        before do
          Author.field :city_id
          @author_1 = Author.create :city_id => 1
          @author_2 = Author.create :city_id => 3
          City.has_many :authors
          Country.has_many :writers, :through => :cities, :source => :authors
        end

        it "finds the correct records" do
          country = Country.create :id => 1
          expect(country.writers).to eq([@author_1])
        end
      end

      context "without the source association on the join model" do
        before do
          Country.has_many :publishers, :through => :cities
        end

        it "raises an ArgumentError" do
          country = Country.create :id => 1
          expect { country.publishers }.to raise_error(ArgumentError, "Could not find the source association :publishers on City")
        end
      end
    end
  end

  describe "#belongs_to" do

    context "with an ActiveHash parent" do
      it "find the correct records" do
        Author.belongs_to :city
        city = City.create
        author = Author.create :city_id => city.id
        expect(author.city).to eq(city)
      end

      it "returns nil when the record does not exist" do
        Author.belongs_to :city
        author = Author.create :city_id => 123
        expect(author.city).to be_nil
      end
    end

    describe "#parent=" do
      before do
        Author.belongs_to :city
        @city = City.create :id => 1
      end

      it "sets the underlying id of the parent" do
        author = Author.new
        author.city = @city
        expect(author.city_id).to eq(@city.id)
      end

      it "works from hash assignment" do
        author = Author.new :city => @city
        expect(author.city_id).to eq(@city.id)
        expect(author.city).to eq(@city)
      end

      it "works with nil" do
        author = Author.new :city => @city
        expect(author.city_id).to eq(@city.id)
        expect(author.city).to eq(@city)

        author.city = nil
        expect(author.city_id).to be_nil
        expect(author.city).to be_nil
      end
    end

    describe "with a different foreign key" do
      before do
        Author.belongs_to :residence, :class_name => "City", :foreign_key => "city_id"
        @city = City.create :id => 1
      end

      it "works" do
        author = Author.new
        author.residence = @city
        expect(author.city_id).to eq(@city.id)
      end
    end

    describe "with a different primary key" do
      before do
        City.field :long_identifier
        Author.belongs_to :city, :primary_key => "long_identifier"
        @city = City.create :id => 1, :long_identifier => "123"
      end

      it "works" do
        author = Author.new
        author.city = @city
        expect(author.city_id).to eq(@city.long_identifier)
      end
    end
  end

  describe "#has_one" do
    context "with ActiveHash children" do
      context "with default options" do
        before do
          Author.field :city_id
          City.has_one :author
        end

        it "find the correct records" do
          author = Author.create :city_id => 1
          city = City.create :id => 1
          expect(city.author).to eq(author)
        end

        it "returns nil when there are no records" do
          Author.create :city_id => 10
          city = City.create :id => 1
          expect(city.author).to be_nil
        end
      end

      context "with a primary_key option" do
        before do
          Author.field :city_id
          City.field :author_identifier
          City.has_one :author, :primary_key => :author_identifier
        end

        it "find the correct records" do
          Author.create :city_id => 1
          author = Author.create :city_id => 10
          city = City.create :id => 1, :author_identifier => 10
          expect(city.author).to eq(author)
        end

        it "returns nil when there are no records" do
          Author.create :city_id => 1
          city = City.create :id => 1, :author_identifier => 10
          expect(city.author).to be_nil
        end
      end

      context "with a foreign_key option" do
        before do
          Author.field :city_id
          Author.field :city_identifier
          City.has_one :author, :foreign_key => :city_identifier
        end

        it "find the correct records" do
          Author.create :city_id => 1, :city_identifier => 1
          author = Author.create :city_id => 1, :city_identifier => 10
          Author.create :city_id => 10, :city_identifier => 5
          city = City.create :id => 10
          expect(city.author).to eq(author)
        end

        it "returns nil when there are no records" do
          Author.create :city_id => 1, :city_identifier => 1
          Author.create :city_id => 10, :city_identifier => 5
          city = City.create :id => 10
          expect(city.author).to be_nil
        end
      end
    end
  end

  describe "#marked_for_destruction?" do
    it "should return false" do
      expect(City.new.marked_for_destruction?).to eq(false)
    end
  end

end
